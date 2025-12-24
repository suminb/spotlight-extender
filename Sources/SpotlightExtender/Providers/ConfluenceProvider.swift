import Foundation
import Logging

/// Provider for indexing Confluence wiki documents
/// Supports both Confluence Server/Data Center and Confluence Cloud
public actor ConfluenceProvider: SourceProvider {
    public nonisolated let identifier = "confluence"
    public nonisolated let displayName = "Confluence Wiki"
    
    private var baseURL: URL?
    private var personalAccessToken: String?
    private var spaceKeys: [String] = [] // Optional: limit to specific spaces
    private var pageLimit: Int = 100 // Pages per request
    private var maxPages: Int? = nil // Max total pages to fetch (nil = unlimited)
    private var requestsPerSecond: Double = 2.0 // Rate limit: requests per second
    private let logger = Logger(label: "com.spotlightextender.confluence")
    
    private let session: URLSession
    private var lastRequestTime: Date?
    
    public init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 300
        self.session = URLSession(configuration: config)
    }
    
    public nonisolated var isConfigured: Bool {
        // Note: This is a simplification - actual check happens in configure()
        false
    }
    
    // MARK: - Configuration
    
    public func configure(settings: [String: Any]) async throws {
        guard let urlString = settings["baseURL"] as? String,
              let url = URL(string: urlString) else {
            throw ConfluenceError.missingBaseURL
        }
        
        guard let token = settings["personalAccessToken"] as? String, !token.isEmpty else {
            throw ConfluenceError.missingToken
        }
        
        self.baseURL = url
        self.personalAccessToken = token
        
        // Optional settings
        if let spaces = settings["spaceKeys"] as? [String] {
            self.spaceKeys = spaces
        } else if let spacesString = settings["spaceKeys"] as? String {
            self.spaceKeys = spacesString.split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) }
        }
        
        if let limit = settings["pageLimit"] as? Int {
            self.pageLimit = min(limit, 100) // Confluence max is 100
        }
        
        if let rps = settings["requestsPerSecond"] as? Double {
            self.requestsPerSecond = max(0.1, rps) // Minimum 0.1 rps (1 request per 10 seconds)
        } else if let rpsString = settings["requestsPerSecond"] as? String, let rps = Double(rpsString) {
            self.requestsPerSecond = max(0.1, rps)
        }
        
        if let max = settings["maxPages"] as? Int {
            self.maxPages = max > 0 ? max : nil
        } else if let maxString = settings["maxPages"] as? String, let max = Int(maxString) {
            self.maxPages = max > 0 ? max : nil
        }
        
        logger.info("Confluence provider configured", metadata: [
            "baseURL": .string(url.absoluteString),
            "spaces": .string(spaceKeys.isEmpty ? "all" : spaceKeys.joined(separator: ", ")),
            "requestsPerSecond": .stringConvertible(requestsPerSecond)
        ])
    }
    
    // MARK: - SourceProvider Implementation
    
    public func fetchDocuments(since: Date?) async throws -> [IndexableDocument] {
        guard let baseURL = baseURL, personalAccessToken != nil else {
            throw ConfluenceError.notConfigured
        }
        
        let maxPagesInfo = maxPages.map { String($0) } ?? "unlimited"
        logger.info("Fetching Confluence documents", metadata: [
            "since": .string(since?.ISO8601Format() ?? "beginning"),
            "spaces": .string(spaceKeys.isEmpty ? "all" : spaceKeys.joined(separator: ", ")),
            "maxPages": .string(maxPagesInfo)
        ])
        
        var allDocuments: [IndexableDocument] = []
        var start = 0
        var hasMore = true
        var errorCount = 0
        
        while hasMore {
            let (pages, total) = try await fetchPages(baseURL: baseURL, since: since, start: start)
            
            // Determine effective total based on maxPages limit
            let effectiveTotal = maxPages.map { min($0, total) } ?? total
            
            logger.info("Fetching page contents", metadata: [
                "batch": .stringConvertible(pages.count),
                "progress": .string("\(start)/\(effectiveTotal)")
            ])
            
            for (index, page) in pages.enumerated() {
                // Check if we've hit the max pages limit
                if let max = maxPages, allDocuments.count >= max {
                    logger.info("Reached max pages limit", metadata: [
                        "maxPages": .stringConvertible(max)
                    ])
                    hasMore = false
                    break
                }
                
                logger.info("Fetching page", metadata: [
                    "title": .string(page.title),
                    "index": .string("\(start + index + 1)/\(effectiveTotal)")
                ])
                
                do {
                    if let document = try await fetchPageContent(baseURL: baseURL, page: page) {
                        allDocuments.append(document)
                    }
                } catch {
                    errorCount += 1
                    logger.warning("Failed to fetch page content, skipping", metadata: [
                        "pageId": .string(page.id),
                        "title": .string(page.title),
                        "error": .string(error.localizedDescription)
                    ])
                }
            }
            
            start += pages.count
            
            // Check both pagination and max limit
            if let max = maxPages, allDocuments.count >= max {
                hasMore = false
            } else {
                hasMore = start < total
            }
        }
        
        if errorCount > 0 {
            logger.warning("Some pages could not be fetched", metadata: [
                "errorCount": .stringConvertible(errorCount),
                "successCount": .stringConvertible(allDocuments.count)
            ])
        }
        
        logger.info("Completed fetching Confluence documents", metadata: [
            "count": .stringConvertible(allDocuments.count)
        ])
        
        return allDocuments
    }
    
    public func fetchDocument(id: String) async throws -> IndexableDocument? {
        guard let baseURL = baseURL, personalAccessToken != nil else {
            throw ConfluenceError.notConfigured
        }
        
        let page = try await fetchSinglePage(baseURL: baseURL, pageId: id)
        return try await fetchPageContent(baseURL: baseURL, page: page)
    }
    
    public func getDeletedDocumentIds(since: Date?) async throws -> [String] {
        // Confluence doesn't have a direct API for deleted pages
        // This would require maintaining a local cache of known page IDs
        // For now, return empty - full reindex can be used to clean up
        return []
    }
    
    public func validateConfiguration() async throws -> Bool {
        guard let baseURL = baseURL, personalAccessToken != nil else {
            return false
        }
        
        // Test the connection by fetching a simple content list (works on all Confluence versions)
        // Using limit=1 to minimize data transfer
        var components = URLComponents(url: baseURL.appendingPathComponent("rest/api/content"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "limit", value: "1"),
            URLQueryItem(name: "type", value: "page")
        ]
        
        guard let url = components.url else {
            return false
        }
        
        logger.debug("Validating Confluence connection", metadata: [
            "url": .string(url.absoluteString)
        ])
        
        do {
            let (data, response) = try await makeRequest(url: url)
            
            guard let httpResponse = response as? HTTPURLResponse else {
                return false
            }
            
            logger.debug("Confluence validation response", metadata: [
                "statusCode": .stringConvertible(httpResponse.statusCode),
                "dataSize": .stringConvertible(data.count)
            ])
            
            if httpResponse.statusCode == 200 {
                logger.info("Confluence configuration validated successfully")
                return true
            } else if httpResponse.statusCode == 401 {
                logger.error("Confluence authentication failed - invalid token")
                throw ConfluenceError.invalidCredentials
            } else if httpResponse.statusCode == 403 {
                logger.error("Confluence access forbidden - check token permissions")
                throw ConfluenceError.forbidden
            } else {
                logger.error("Confluence validation failed", metadata: [
                    "statusCode": .stringConvertible(httpResponse.statusCode)
                ])
                return false
            }
        } catch let error as ConfluenceError {
            throw error
        } catch {
            logger.error("Confluence validation error", metadata: [
                "error": .string(error.localizedDescription)
            ])
            throw ConfluenceError.connectionFailed(error.localizedDescription)
        }
    }
    
    // MARK: - API Methods
    
    private func fetchPages(baseURL: URL, since: Date?, start: Int) async throws -> (pages: [ConfluencePage], total: Int) {
        // Build CQL query
        var cqlParts: [String] = ["type=page"]
        
        if !spaceKeys.isEmpty {
            let spaceFilter = spaceKeys.map { "space=\"\($0)\"" }.joined(separator: " OR ")
            cqlParts.append("(\(spaceFilter))")
        }
        
        if let since = since {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withFullDate]
            let dateString = formatter.string(from: since)
            cqlParts.append("lastModified >= \"\(dateString)\"")
        }
        
        let cql = cqlParts.joined(separator: " AND ")
        
        var components = URLComponents(url: baseURL.appendingPathComponent("rest/api/content/search"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "cql", value: cql),
            URLQueryItem(name: "limit", value: String(pageLimit)),
            URLQueryItem(name: "start", value: String(start)),
            URLQueryItem(name: "expand", value: "space,version,ancestors")
        ]
        
        guard let url = components.url else {
            throw ConfluenceError.invalidURL
        }
        
        let (data, response) = try await makeRequest(url: url)
        try validateResponse(response)
        
        let searchResult = try JSONDecoder().decode(ConfluenceSearchResult.self, from: data)
        
        return (searchResult.results, searchResult.totalSize)
    }
    
    private func fetchSinglePage(baseURL: URL, pageId: String) async throws -> ConfluencePage {
        var components = URLComponents(url: baseURL.appendingPathComponent("rest/api/content/\(pageId)"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "expand", value: "space,version,ancestors,body.storage")
        ]
        
        guard let url = components.url else {
            throw ConfluenceError.invalidURL
        }
        
        let (data, response) = try await makeRequest(url: url)
        try validateResponse(response)
        
        return try JSONDecoder().decode(ConfluencePage.self, from: data)
    }
    
    private func fetchPageContent(baseURL: URL, page: ConfluencePage) async throws -> IndexableDocument? {
        // If we already have the body, use it; otherwise fetch it
        let content: String
        if let body = page.body?.storage?.value {
            content = HTMLTextExtractor.extractText(from: body)
        } else {
            // Fetch page with body
            var components = URLComponents(url: baseURL.appendingPathComponent("rest/api/content/\(page.id)"), resolvingAgainstBaseURL: false)!
            components.queryItems = [
                URLQueryItem(name: "expand", value: "body.storage")
            ]
            
            guard let url = components.url else {
                throw ConfluenceError.invalidURL
            }
            
            let (data, response) = try await makeRequest(url: url)
            try validateResponse(response)
            
            let fullPage = try JSONDecoder().decode(ConfluencePage.self, from: data)
            content = HTMLTextExtractor.extractText(from: fullPage.body?.storage?.value ?? "")
        }
        
        // Build the web URL for this page
        let pageURL = baseURL.appendingPathComponent("pages/viewpage.action")
        var urlComponents = URLComponents(url: pageURL, resolvingAgainstBaseURL: false)
        urlComponents?.queryItems = [URLQueryItem(name: "pageId", value: page.id)]
        
        // Build breadcrumb from ancestors
        var keywords: [String] = []
        if let spaceName = page.space?.name {
            keywords.append(spaceName)
        }
        if let ancestors = page.ancestors {
            keywords.append(contentsOf: ancestors.compactMap { $0.title })
        }
        
        return IndexableDocument(
            id: page.id,
            title: page.title,
            content: content,
            url: urlComponents?.url,
            source: identifier,
            contentType: .html,
            createdAt: page.version?.when,
            modifiedAt: page.version?.when,
            author: page.version?.by?.displayName,
            keywords: keywords,
            metadata: [
                "spaceKey": page.space?.key ?? "",
                "spaceName": page.space?.name ?? "",
                "version": String(page.version?.number ?? 1)
            ]
        )
    }
    
    // MARK: - HTTP Helpers
    
    private func makeRequest(url: URL) async throws -> (Data, URLResponse) {
        // Throttle requests to respect rate limit
        await throttle()
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        
        // Use Bearer token authentication (Personal Access Token)
        if let token = personalAccessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        
        lastRequestTime = Date()
        return try await session.data(for: request)
    }
    
    /// Throttle requests to respect rate limit
    private func throttle() async {
        guard requestsPerSecond > 0 else { return }
        
        let minInterval = 1.0 / requestsPerSecond
        
        if let lastTime = lastRequestTime {
            let elapsed = Date().timeIntervalSince(lastTime)
            let waitTime = minInterval - elapsed
            
            if waitTime > 0 {
                logger.debug("Rate limiting: waiting \(String(format: "%.2f", waitTime))s")
                try? await Task.sleep(nanoseconds: UInt64(waitTime * 1_000_000_000))
            }
        }
    }
    
    private func validateResponse(_ response: URLResponse) throws {
        guard let httpResponse = response as? HTTPURLResponse else {
            throw ConfluenceError.invalidResponse
        }
        
        switch httpResponse.statusCode {
        case 200...299:
            return
        case 401:
            throw ConfluenceError.invalidCredentials
        case 403:
            throw ConfluenceError.forbidden
        case 404:
            throw ConfluenceError.pageNotFound("")
        case 429:
            throw ConfluenceError.rateLimited
        default:
            throw ConfluenceError.apiError("HTTP \(httpResponse.statusCode)")
        }
    }
}

// MARK: - Confluence API Response Models

struct ConfluenceSearchResult: Codable {
    let results: [ConfluencePage]
    let start: Int
    let limit: Int
    let size: Int
    let totalSize: Int
    
    enum CodingKeys: String, CodingKey {
        case results, start, limit, size, totalSize
    }
}

struct ConfluencePage: Codable {
    let id: String
    let type: String?
    let status: String?
    let title: String
    let space: ConfluenceSpace?
    let version: ConfluenceVersion?
    let ancestors: [ConfluenceAncestor]?
    let body: ConfluenceBody?
    
    struct Links: Codable {
        let webui: String?
        let base: String?
        
        enum CodingKeys: String, CodingKey {
            case webui, base
        }
    }
}

struct ConfluenceSpace: Codable {
    let id: Int?
    let key: String?
    let name: String?
    let type: String?
}

struct ConfluenceVersion: Codable {
    let number: Int
    let when: Date?
    let by: ConfluenceUser?
    
    enum CodingKeys: String, CodingKey {
        case number, when, by
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        number = try container.decode(Int.self, forKey: .number)
        by = try container.decodeIfPresent(ConfluenceUser.self, forKey: .by)
        
        // Parse Confluence date format
        if let dateString = try container.decodeIfPresent(String.self, forKey: .when) {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = formatter.date(from: dateString) {
                when = date
            } else {
                // Try without fractional seconds
                formatter.formatOptions = [.withInternetDateTime]
                when = formatter.date(from: dateString)
            }
        } else {
            when = nil
        }
    }
}

struct ConfluenceUser: Codable {
    let type: String?
    let username: String?
    let displayName: String?
    let userKey: String?
    
    enum CodingKeys: String, CodingKey {
        case type, username, displayName, userKey
    }
}

struct ConfluenceAncestor: Codable {
    let id: String?
    let type: String?
    let status: String?
    let title: String?
}

struct ConfluenceBody: Codable {
    let storage: ConfluenceStorage?
}

struct ConfluenceStorage: Codable {
    let value: String?
    let representation: String?
}

// MARK: - Confluence Errors

public enum ConfluenceError: Error, LocalizedError {
    case notConfigured
    case missingBaseURL
    case missingToken
    case invalidCredentials
    case invalidURL
    case invalidResponse
    case forbidden
    case pageNotFound(String)
    case rateLimited
    case connectionFailed(String)
    case apiError(String)
    
    public var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "Confluence provider is not configured"
        case .missingBaseURL:
            return "Confluence base URL is required"
        case .missingToken:
            return "Personal Access Token is required"
        case .invalidCredentials:
            return "Invalid or expired Personal Access Token"
        case .invalidURL:
            return "Invalid URL"
        case .invalidResponse:
            return "Invalid response from Confluence"
        case .forbidden:
            return "Access forbidden - check token permissions"
        case .pageNotFound(let id):
            return "Page not found: \(id)"
        case .rateLimited:
            return "Rate limited by Confluence - please wait"
        case .connectionFailed(let message):
            return "Connection failed: \(message)"
        case .apiError(let message):
            return "Confluence API error: \(message)"
        }
    }
}

