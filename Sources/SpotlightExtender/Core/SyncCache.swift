import Foundation
import Logging

/// Cache for tracking when pages were last fetched
public actor SyncCache {
    private var cache: [String: PageCacheEntry] = [:]
    private let cacheFile: URL
    private let logger = Logger(label: "com.spotlightextender.cache")
    
    public struct PageCacheEntry: Codable {
        public let pageId: String
        public let title: String
        public let lastFetched: Date
        public let contentHash: String?
        
        public init(pageId: String, title: String, lastFetched: Date = Date(), contentHash: String? = nil) {
            self.pageId = pageId
            self.title = title
            self.lastFetched = lastFetched
            self.contentHash = contentHash
        }
    }
    
    public init(source: String) {
        let cacheDir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
            .appendingPathComponent("SpotlightExtender", isDirectory: true)
        
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        
        self.cacheFile = cacheDir.appendingPathComponent("\(source)-cache.json")
        
        // Load existing cache
        if let data = try? Data(contentsOf: cacheFile) {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            if let loaded = try? decoder.decode([String: PageCacheEntry].self, from: data) {
                self.cache = loaded
                logger.info("Loaded cache", metadata: [
                    "entries": .stringConvertible(loaded.count),
                    "path": .string(cacheFile.path)
                ])
            }
        }
    }
    
    /// Check if a page needs to be fetched based on TTL
    /// - Parameters:
    ///   - pageId: The page ID
    ///   - ttl: Time-to-live in seconds (pages fetched within this time are considered fresh)
    /// - Returns: true if the page should be fetched, false if it's still fresh
    public func needsFetch(pageId: String, ttl: TimeInterval) -> Bool {
        guard let entry = cache[pageId] else {
            return true // Never fetched
        }
        
        let age = Date().timeIntervalSince(entry.lastFetched)
        return age > ttl
    }
    
    /// Check if a page was ever fetched
    public func wasFetched(pageId: String) -> Bool {
        return cache[pageId] != nil
    }
    
    /// Get the last fetch time for a page
    public func lastFetchTime(pageId: String) -> Date? {
        return cache[pageId]?.lastFetched
    }
    
    /// Mark a page as fetched
    public func markFetched(pageId: String, title: String, contentHash: String? = nil) {
        cache[pageId] = PageCacheEntry(
            pageId: pageId,
            title: title,
            lastFetched: Date(),
            contentHash: contentHash
        )
    }
    
    /// Save cache to disk
    public func save() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(cache)
        try data.write(to: cacheFile)
        
        logger.debug("Saved cache", metadata: [
            "entries": .stringConvertible(cache.count),
            "path": .string(cacheFile.path)
        ])
    }
    
    /// Get cache statistics
    public func getStats() -> (total: Int, fresh: Int, stale: Int, ttl: TimeInterval) {
        let ttl: TimeInterval = 3600 // 1 hour default for stats
        var fresh = 0
        var stale = 0
        
        for entry in cache.values {
            let age = Date().timeIntervalSince(entry.lastFetched)
            if age <= ttl {
                fresh += 1
            } else {
                stale += 1
            }
        }
        
        return (cache.count, fresh, stale, ttl)
    }
    
    /// Get all cached page IDs
    public func getAllCachedIds() -> Set<String> {
        return Set(cache.keys)
    }
    
    /// Clear the cache
    public func clear() {
        cache.removeAll()
        try? FileManager.default.removeItem(at: cacheFile)
        logger.info("Cache cleared")
    }
}

