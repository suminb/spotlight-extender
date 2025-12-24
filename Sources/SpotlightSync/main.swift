import Foundation
import ArgumentParser
import SpotlightExtender
import Logging

@main
struct SpotlightSync: AsyncParsableCommand {
    static var configuration = CommandConfiguration(
        commandName: "spotlight-sync",
        abstract: "Sync documents from external sources to Spotlight",
        version: SpotlightExtender.version,
        subcommands: [Sync.self, Status.self, Configure.self, Test.self, Clear.self],
        defaultSubcommand: Sync.self
    )
}

// MARK: - Sync Command

struct Sync: AsyncParsableCommand {
    static var configuration = CommandConfiguration(
        abstract: "Sync documents from configured sources"
    )
    
    @Option(name: .shortAndLong, help: "Specific source to sync (e.g., notion, wiki)")
    var source: String?
    
    @Flag(name: .shortAndLong, help: "Run continuously with periodic syncs")
    var daemon: Bool = false
    
    @Option(name: .shortAndLong, help: "Sync interval in seconds (for daemon mode)")
    var interval: Int = 300
    
    @Flag(name: .long, help: "Save as local files (works with mdfind, Spotlight, Alfred, etc.)")
    var files: Bool = false
    
    mutating func run() async throws {
        LoggingSystem.bootstrap { label in
            var handler = StreamLogHandler.standardOutput(label: label)
            handler.logLevel = .info
            return handler
        }
        
        let logger = Logger(label: "com.spotlightextender.cli")
        
        guard SpotlightExtender.isAvailable else {
            logger.error("Spotlight indexing is not available on this system")
            throw ExitCode.failure
        }
        
        let (_, registry, syncManager) = await SpotlightExtender.create()
        
        // Load configuration
        let configManager = ConfigurationManager()
        try await configManager.loadAndApply(to: registry)
        
        if files {
            // Use file-based indexing
            try await syncWithFiles(registry: registry, logger: logger)
        } else if daemon {
            logger.info("Starting daemon mode", metadata: [
                "interval": .stringConvertible(interval)
            ])
            
            // Start periodic sync for all enabled providers
            let providers = await registry.enabledProviders()
            for provider in providers {
                await syncManager.startPeriodicSync(for: provider.identifier, interval: TimeInterval(interval))
            }
            
            // Keep running
            try await Task.sleep(nanoseconds: .max)
        } else {
            // Single sync using Core Spotlight
            if let sourceId = source {
                if let provider = await registry.provider(for: sourceId) {
                    let result = await syncManager.syncProvider(provider)
                    printResult(result)
                } else {
                    logger.error("Source not found", metadata: ["source": .string(sourceId)])
                    throw ExitCode.failure
                }
            } else {
                let results = await syncManager.syncAll()
                for result in results {
                    printResult(result)
                }
            }
        }
    }
    
    private func syncWithFiles(registry: ProviderRegistry, logger: Logger) async throws {
        let fileIndexer = FileBasedIndexer()
        let providers: [any SourceProvider]
        
        if let sourceId = source {
            if let provider = await registry.provider(for: sourceId) {
                providers = [provider]
            } else {
                logger.error("Source not found", metadata: ["source": .string(sourceId)])
                throw ExitCode.failure
            }
        } else {
            providers = await registry.enabledProviders()
        }
        
        for provider in providers {
            let startTime = Date()
            logger.info("Syncing with file-based indexing", metadata: [
                "provider": .string(provider.identifier)
            ])
            
            do {
                let config = await registry.configuration(for: provider.identifier)
                let documents = try await provider.fetchDocuments(since: config?.lastSyncDate)
                try await fileIndexer.indexDocuments(documents)
                
                let duration = Date().timeIntervalSince(startTime)
                print("✓ \(provider.identifier): Saved \(documents.count) documents as files (\(String(format: "%.2f", duration))s)")
                print("  📁 Location: \(await fileIndexer.getIndexPath())/\(provider.identifier)")
            } catch {
                print("✗ \(provider.identifier): Failed - \(error.localizedDescription)")
            }
        }
    }
    
    private func printResult(_ result: SyncResult) {
        if result.isSuccess {
            print("✓ \(result.source): Indexed \(result.documentsIndexed) documents, removed \(result.documentsRemoved) (\(String(format: "%.2f", result.duration))s)")
        } else {
            print("✗ \(result.source): Failed - \(result.errors.map(\.description).joined(separator: ", "))")
        }
    }
}

// MARK: - Status Command

struct Status: AsyncParsableCommand {
    static var configuration = CommandConfiguration(
        abstract: "Show sync status for all sources"
    )
    
    mutating func run() async throws {
        let (_, registry, _) = await SpotlightExtender.create()
        
        let configManager = ConfigurationManager()
        try await configManager.loadAndApply(to: registry)
        
        let providers = await registry.allProviders()
        
        print("SpotlightExtender v\(SpotlightExtender.version)")
        print("Spotlight Available: \(SpotlightExtender.isAvailable ? "Yes" : "No")")
        print("")
        print("Configured Sources:")
        print("-------------------")
        
        for provider in providers {
            let config = await registry.configuration(for: provider.identifier)
            let status = config?.isEnabled == true ? "enabled" : "disabled"
            let lastSync = config?.lastSyncDate?.formatted() ?? "never"
            
            print("• \(provider.displayName) (\(provider.identifier))")
            print("  Status: \(status)")
            print("  Last sync: \(lastSync)")
            print("  Configured: \(provider.isConfigured ? "Yes" : "No")")
            print("")
        }
    }
}

// MARK: - Configure Command

struct Configure: AsyncParsableCommand {
    static var configuration = CommandConfiguration(
        abstract: "Configure a source provider",
        discussion: """
        Configure a source provider with authentication and settings.
        
        Examples:
          # Configure Confluence wiki
          spotlight-sync configure confluence \\
            --base-url "https://wiki.company.com" \\
            --token "your-personal-access-token" \\
            --enable
          
          # Configure Confluence with specific spaces
          spotlight-sync configure confluence \\
            --base-url "https://wiki.company.com" \\
            --token "your-pat" \\
            --space-keys "DEV,DOCS,TEAM" \\
            --enable
          
          # Configure Notion
          spotlight-sync configure notion \\
            --api-key "secret_xxx" \\
            --enable
        """
    )
    
    @Argument(help: "Source identifier (confluence, notion, wiki)")
    var source: String
    
    @Option(name: .long, help: "API key (for Notion)")
    var apiKey: String?
    
    @Option(name: .long, help: "Personal Access Token (for Confluence)")
    var token: String?
    
    @Option(name: .long, help: "Base URL of the wiki server (e.g., https://wiki.company.com)")
    var baseURL: String?
    
    @Option(name: .long, help: "Comma-separated space keys to sync (optional, syncs all if not specified)")
    var spaceKeys: String?
    
    @Option(name: .long, help: "Rate limit: requests per second (default: 2.0)")
    var rateLimit: Double?
    
    @Option(name: .long, help: "Max pages to fetch (for testing, default: unlimited)")
    var maxPages: Int?
    
    @Option(name: .long, help: "Cache TTL in seconds - skip pages fetched within this time (default: 3600 = 1 hour)")
    var cacheTTL: Int?
    
    @Option(name: .long, help: "Workspace ID (for Notion)")
    var workspaceId: String?
    
    @Option(name: .long, help: "Sync interval in seconds (default: 300)")
    var syncInterval: Int = 300
    
    @Flag(name: .long, help: "Enable this source")
    var enable: Bool = false
    
    @Flag(name: .long, help: "Disable this source")
    var disable: Bool = false
    
    @Flag(name: .long, help: "Test the connection after saving")
    var test: Bool = false
    
    mutating func run() async throws {
        let configManager = ConfigurationManager()
        
        var settings: [String: String] = [:]
        
        // Handle different authentication methods
        if let apiKey = apiKey {
            settings["apiKey"] = apiKey
        }
        if let token = token {
            settings["personalAccessToken"] = token
        }
        if let baseURL = baseURL {
            settings["baseURL"] = baseURL
        }
        if let spaceKeys = spaceKeys {
            settings["spaceKeys"] = spaceKeys
        }
        if let rateLimit = rateLimit {
            settings["requestsPerSecond"] = String(rateLimit)
        }
        if let maxPages = maxPages {
            settings["maxPages"] = String(maxPages)
        }
        if let cacheTTL = cacheTTL {
            settings["cacheTTL"] = String(cacheTTL)
        }
        if let workspaceId = workspaceId {
            settings["workspaceId"] = workspaceId
        }
        
        let isEnabled = enable || !disable
        
        let config = ProviderConfiguration(
            identifier: source,
            isEnabled: isEnabled,
            syncInterval: TimeInterval(syncInterval),
            settings: settings
        )
        
        try configManager.save(config)
        print("✓ Configuration saved for \(source)")
        
        // Optionally test the connection
        if test {
            print("Testing connection...")
            
            let (_, registry, _) = await SpotlightExtender.create()
            try await configManager.loadAndApply(to: registry)
            
            guard let provider = await registry.provider(for: source) else {
                print("✗ Provider not found: \(source)")
                throw ExitCode.failure
            }
            
            do {
                let isValid = try await provider.validateConfiguration()
                if isValid {
                    print("✓ Connection successful!")
                } else {
                    print("✗ Connection failed - please check your settings")
                    throw ExitCode.failure
                }
            } catch {
                print("✗ Connection error: \(error.localizedDescription)")
                throw ExitCode.failure
            }
        }
    }
}

// MARK: - Test Command

struct Test: AsyncParsableCommand {
    static var configuration = CommandConfiguration(
        abstract: "Test connection to a configured source"
    )
    
    @Argument(help: "Source identifier to test (confluence, notion, wiki)")
    var source: String
    
    @Flag(name: .shortAndLong, help: "Show verbose debug output")
    var verbose: Bool = false
    
    mutating func run() async throws {
        let isVerbose = verbose
        LoggingSystem.bootstrap { label in
            var handler = StreamLogHandler.standardOutput(label: label)
            handler.logLevel = isVerbose ? .debug : .info
            return handler
        }
        
        let configManager = ConfigurationManager()
        let (_, registry, _) = await SpotlightExtender.create()
        
        try await configManager.loadAndApply(to: registry)
        
        guard let provider = await registry.provider(for: source) else {
            print("✗ Provider not found: \(source)")
            print("  Available sources: confluence, notion, wiki")
            throw ExitCode.failure
        }
        
        let config = await registry.configuration(for: source)
        guard let config = config else {
            print("✗ No configuration found for \(source)")
            print("  Run: spotlight-sync configure \(source) --help")
            throw ExitCode.failure
        }
        
        print("Testing connection to \(provider.displayName)...")
        if verbose {
            print("  Base URL: \(config.settings["baseURL"] ?? "not set")")
            print("  Token: \(config.settings["personalAccessToken"]?.prefix(8) ?? "not set")...")
            if let spaceKeys = config.settings["spaceKeys"], !spaceKeys.isEmpty {
                print("  Space Keys: \(spaceKeys)")
            }
        }
        
        do {
            let isValid = try await provider.validateConfiguration()
            if isValid {
                print("✓ Connection successful!")
            } else {
                print("✗ Connection failed - please check your settings")
                throw ExitCode.failure
            }
        } catch {
            print("✗ Error: \(error.localizedDescription)")
            if verbose {
                print("  Full error: \(error)")
            }
            throw ExitCode.failure
        }
    }
}

// MARK: - Clear Command

struct Clear: AsyncParsableCommand {
    static var configuration = CommandConfiguration(
        abstract: "Clear indexed documents"
    )
    
    @Option(name: .shortAndLong, help: "Clear documents from specific source")
    var source: String?
    
    @Flag(name: .long, help: "Clear ALL indexed documents")
    var all: Bool = false
    
    mutating func run() async throws {
        let (indexer, _, _) = await SpotlightExtender.create()
        
        if all {
            print("Clearing ALL indexed documents...")
            try await indexer.removeAllDocuments()
            print("✓ All documents cleared")
        } else if let source = source {
            print("Clearing documents from \(source)...")
            try await indexer.removeAllDocuments(from: source)
            print("✓ Documents from \(source) cleared")
        } else {
            print("Please specify --source or --all")
            throw ExitCode.failure
        }
    }
}

