import Foundation
import Logging

/// Registry for managing source providers
public actor ProviderRegistry {
    private var providers: [String: any SourceProvider] = [:]
    private var configurations: [String: ProviderConfiguration] = [:]
    private let logger = Logger(label: "com.spotlightextender.registry")
    
    public init() {}
    
    /// Register a new provider
    /// - Parameter provider: The provider to register
    public func register(_ provider: any SourceProvider) {
        providers[provider.identifier] = provider
        logger.info("Registered provider", metadata: [
            "identifier": .string(provider.identifier),
            "name": .string(provider.displayName)
        ])
    }
    
    /// Get a provider by identifier
    /// - Parameter identifier: The provider identifier
    /// - Returns: The provider if found
    public func provider(for identifier: String) -> (any SourceProvider)? {
        return providers[identifier]
    }
    
    /// Get all registered providers
    /// - Returns: Array of all providers
    public func allProviders() -> [any SourceProvider] {
        return Array(providers.values)
    }
    
    /// Get all enabled providers
    /// - Returns: Array of enabled providers
    public func enabledProviders() -> [any SourceProvider] {
        return providers.values.filter { provider in
            configurations[provider.identifier]?.isEnabled ?? false
        }
    }
    
    /// Configure a provider
    /// - Parameters:
    ///   - identifier: Provider identifier
    ///   - configuration: Configuration to apply
    public func configure(_ identifier: String, with configuration: ProviderConfiguration) async throws {
        configurations[identifier] = configuration
        
        if let provider = providers[identifier] {
            // Convert settings to [String: Any]
            let settings: [String: Any] = configuration.settings.reduce(into: [:]) { $0[$1.key] = $1.value }
            try await provider.configure(settings: settings)
            
            logger.info("Configured provider", metadata: [
                "identifier": .string(identifier),
                "enabled": .stringConvertible(configuration.isEnabled)
            ])
        }
    }
    
    /// Get configuration for a provider
    /// - Parameter identifier: Provider identifier
    /// - Returns: Configuration if exists
    public func configuration(for identifier: String) -> ProviderConfiguration? {
        return configurations[identifier]
    }
    
    /// Update last sync date for a provider
    /// - Parameters:
    ///   - identifier: Provider identifier
    ///   - date: Sync date
    public func updateLastSync(_ identifier: String, date: Date) {
        if var config = configurations[identifier] {
            config = ProviderConfiguration(
                identifier: config.identifier,
                isEnabled: config.isEnabled,
                syncInterval: config.syncInterval,
                lastSyncDate: date,
                settings: config.settings
            )
            configurations[identifier] = config
        }
    }
    
    /// Register default providers
    public func registerDefaults() {
        register(NotionProvider())
        register(ConfluenceProvider())
        register(WikiProvider())
        logger.info("Registered default providers")
    }
}

