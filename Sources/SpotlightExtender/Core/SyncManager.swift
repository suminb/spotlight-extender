import Foundation
import Logging

/// Manages synchronization of documents from all sources
public actor SyncManager {
    private let indexer: SpotlightIndexer
    private let registry: ProviderRegistry
    private let logger = Logger(label: "com.spotlightextender.sync")
    
    private var syncTasks: [String: Task<Void, Never>] = [:]
    private var lastSyncResults: [String: SyncResult] = [:]
    
    public init(indexer: SpotlightIndexer, registry: ProviderRegistry) {
        self.indexer = indexer
        self.registry = registry
    }
    
    /// Sync all enabled providers
    /// - Returns: Array of sync results
    public func syncAll() async -> [SyncResult] {
        let providers = await registry.enabledProviders()
        
        logger.info("Starting sync for all enabled providers", metadata: [
            "count": .stringConvertible(providers.count)
        ])
        
        var results: [SyncResult] = []
        
        for provider in providers {
            let result = await syncProvider(provider)
            results.append(result)
        }
        
        return results
    }
    
    /// Sync a specific provider
    /// - Parameter provider: The provider to sync
    /// - Returns: Sync result
    public func syncProvider(_ provider: any SourceProvider) async -> SyncResult {
        let startTime = Date()
        let identifier = provider.identifier
        
        logger.info("Starting sync", metadata: [
            "provider": .string(identifier)
        ])
        
        do {
            // Get last sync date
            let config = await registry.configuration(for: identifier)
            let lastSync = config?.lastSyncDate
            
            // Fetch documents
            let documents = try await provider.fetchDocuments(since: lastSync)
            
            // Index documents
            try await indexer.indexDocuments(documents)
            
            // Handle deletions
            let deletedIds = try await provider.getDeletedDocumentIds(since: lastSync)
            if !deletedIds.isEmpty {
                try await indexer.removeDocuments(ids: deletedIds, source: identifier)
            }
            
            // Update last sync date
            await registry.updateLastSync(identifier, date: Date())
            
            let duration = Date().timeIntervalSince(startTime)
            let result = SyncResult(
                source: identifier,
                documentsIndexed: documents.count,
                documentsRemoved: deletedIds.count,
                duration: duration
            )
            
            lastSyncResults[identifier] = result
            
            logger.info("Sync completed", metadata: [
                "provider": .string(identifier),
                "indexed": .stringConvertible(documents.count),
                "removed": .stringConvertible(deletedIds.count),
                "duration": .stringConvertible(duration)
            ])
            
            return result
            
        } catch {
            let duration = Date().timeIntervalSince(startTime)
            let syncError = SyncError(message: "Sync failed", underlyingError: error)
            
            let result = SyncResult(
                source: identifier,
                documentsIndexed: 0,
                documentsRemoved: 0,
                errors: [syncError],
                duration: duration
            )
            
            lastSyncResults[identifier] = result
            
            logger.error("Sync failed", metadata: [
                "provider": .string(identifier),
                "error": .string(error.localizedDescription)
            ])
            
            return result
        }
    }
    
    /// Start periodic sync for a provider
    /// - Parameters:
    ///   - identifier: Provider identifier
    ///   - interval: Sync interval in seconds
    public func startPeriodicSync(for identifier: String, interval: TimeInterval) async {
        // Cancel existing task if any
        syncTasks[identifier]?.cancel()
        
        guard let provider = await registry.provider(for: identifier) else {
            logger.warning("Provider not found for periodic sync", metadata: [
                "identifier": .string(identifier)
            ])
            return
        }
        
        let task = Task {
            while !Task.isCancelled {
                _ = await syncProvider(provider)
                try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
            }
        }
        
        syncTasks[identifier] = task
        
        logger.info("Started periodic sync", metadata: [
            "provider": .string(identifier),
            "interval": .stringConvertible(interval)
        ])
    }
    
    /// Stop periodic sync for a provider
    /// - Parameter identifier: Provider identifier
    public func stopPeriodicSync(for identifier: String) {
        syncTasks[identifier]?.cancel()
        syncTasks.removeValue(forKey: identifier)
        
        logger.info("Stopped periodic sync", metadata: [
            "provider": .string(identifier)
        ])
    }
    
    /// Stop all periodic syncs
    public func stopAllPeriodicSyncs() {
        for (identifier, task) in syncTasks {
            task.cancel()
            logger.info("Stopped periodic sync", metadata: [
                "provider": .string(identifier)
            ])
        }
        syncTasks.removeAll()
    }
    
    /// Get the last sync result for a provider
    /// - Parameter identifier: Provider identifier
    /// - Returns: Last sync result if available
    public func lastSyncResult(for identifier: String) -> SyncResult? {
        return lastSyncResults[identifier]
    }
}

