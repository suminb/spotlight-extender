import Foundation

/// Main entry point for SpotlightExtender library
public struct SpotlightExtender {
    public static let version = "0.1.0"
    
    /// Create a fully configured SpotlightExtender instance
    /// - Parameter indexName: Optional custom index name
    /// - Returns: Tuple of indexer, registry, and sync manager
    public static func create(indexName: String? = nil) async -> (
        indexer: SpotlightIndexer,
        registry: ProviderRegistry,
        syncManager: SyncManager
    ) {
        let indexer = SpotlightIndexer(indexName: indexName)
        let registry = ProviderRegistry()
        let syncManager = SyncManager(indexer: indexer, registry: registry)
        
        // Register default providers
        await registry.registerDefaults()
        
        return (indexer, registry, syncManager)
    }
    
    /// Check if Spotlight indexing is available
    public static var isAvailable: Bool {
        SpotlightIndexer.isIndexingAvailable()
    }
}

