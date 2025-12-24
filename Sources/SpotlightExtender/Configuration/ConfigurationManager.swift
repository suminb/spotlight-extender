import Foundation
import Logging

/// Manages persistent configuration for providers
public struct ConfigurationManager: Sendable {
    private let configDirectory: URL
    private let logger = Logger(label: "com.spotlightextender.config")
    
    public init(directory: URL? = nil) {
        if let dir = directory {
            self.configDirectory = dir
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            self.configDirectory = appSupport.appendingPathComponent("SpotlightExtender", isDirectory: true)
        }
    }
    
    /// Ensure config directory exists
    private func ensureDirectoryExists() throws {
        try FileManager.default.createDirectory(at: configDirectory, withIntermediateDirectories: true)
    }
    
    /// Save a provider configuration
    /// - Parameter config: Configuration to save
    public func save(_ config: ProviderConfiguration) throws {
        try ensureDirectoryExists()
        
        let fileURL = configDirectory.appendingPathComponent("\(config.identifier).json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(config)
        try data.write(to: fileURL)
        
        logger.info("Saved configuration", metadata: [
            "identifier": .string(config.identifier),
            "path": .string(fileURL.path)
        ])
    }
    
    /// Load a provider configuration
    /// - Parameter identifier: Provider identifier
    /// - Returns: Configuration if exists
    public func load(identifier: String) throws -> ProviderConfiguration? {
        let fileURL = configDirectory.appendingPathComponent("\(identifier).json")
        
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return nil
        }
        
        let data = try Data(contentsOf: fileURL)
        let decoder = JSONDecoder()
        return try decoder.decode(ProviderConfiguration.self, from: data)
    }
    
    /// Load all configurations
    /// - Returns: Dictionary of configurations by identifier
    public func loadAll() throws -> [String: ProviderConfiguration] {
        try ensureDirectoryExists()
        
        var configs: [String: ProviderConfiguration] = [:]
        
        let files = try FileManager.default.contentsOfDirectory(at: configDirectory, includingPropertiesForKeys: nil)
        
        for file in files where file.pathExtension == "json" {
            let data = try Data(contentsOf: file)
            let decoder = JSONDecoder()
            if let config = try? decoder.decode(ProviderConfiguration.self, from: data) {
                configs[config.identifier] = config
            }
        }
        
        return configs
    }
    
    /// Delete a provider configuration
    /// - Parameter identifier: Provider identifier
    public func delete(identifier: String) throws {
        let fileURL = configDirectory.appendingPathComponent("\(identifier).json")
        
        if FileManager.default.fileExists(atPath: fileURL.path) {
            try FileManager.default.removeItem(at: fileURL)
            logger.info("Deleted configuration", metadata: [
                "identifier": .string(identifier)
            ])
        }
    }
    
    /// Load all configurations and apply them to a registry
    /// - Parameter registry: The provider registry
    public func loadAndApply(to registry: ProviderRegistry) async throws {
        let configs = try loadAll()
        
        for (identifier, config) in configs {
            try await registry.configure(identifier, with: config)
        }
        
        logger.info("Applied configurations", metadata: [
            "count": .stringConvertible(configs.count)
        ])
    }
}

