import Foundation

/// Protocol that all document source providers must implement
public protocol SourceProvider: Sendable {
    /// Unique identifier for this source
    var identifier: String { get }
    
    /// Human-readable name of the source
    var displayName: String { get }
    
    /// Whether this provider is currently configured and ready to use
    var isConfigured: Bool { get }
    
    /// Configure the provider with the given settings
    func configure(settings: [String: Any]) async throws
    
    /// Fetch all documents from the source
    /// - Parameter since: Optional date to fetch only documents modified since this date
    /// - Returns: Array of indexable documents
    func fetchDocuments(since: Date?) async throws -> [IndexableDocument]
    
    /// Fetch a single document by ID
    /// - Parameter id: The document ID
    /// - Returns: The document if found, nil otherwise
    func fetchDocument(id: String) async throws -> IndexableDocument?
    
    /// Get IDs of all documents that have been deleted since the last sync
    /// - Parameter since: Date of last sync
    /// - Returns: Array of deleted document IDs
    func getDeletedDocumentIds(since: Date?) async throws -> [String]
    
    /// Validate the current configuration
    func validateConfiguration() async throws -> Bool
}

/// Base configuration for source providers
public struct ProviderConfiguration: Codable, Sendable {
    public let identifier: String
    public var isEnabled: Bool
    public var syncInterval: TimeInterval
    public var lastSyncDate: Date?
    public var settings: [String: String]
    
    public init(
        identifier: String,
        isEnabled: Bool = true,
        syncInterval: TimeInterval = 300, // 5 minutes default
        lastSyncDate: Date? = nil,
        settings: [String: String] = [:]
    ) {
        self.identifier = identifier
        self.isEnabled = isEnabled
        self.syncInterval = syncInterval
        self.lastSyncDate = lastSyncDate
        self.settings = settings
    }
}

