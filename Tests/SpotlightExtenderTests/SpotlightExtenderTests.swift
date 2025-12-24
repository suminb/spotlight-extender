import XCTest
@testable import SpotlightExtender
import Foundation

final class IndexableDocumentTests: XCTestCase {
    
    func testIndexableDocumentToSearchableItem() {
        let document = IndexableDocument(
            id: "test-123",
            title: "Test Document",
            content: "This is test content for searching",
            url: URL(string: "https://notion.so/page/test-123"),
            source: "notion",
            contentType: .document,
            createdAt: Date(),
            modifiedAt: Date(),
            author: "Test Author",
            keywords: ["test", "document"]
        )
        
        let searchableItem = document.toSearchableItem()
        
        XCTAssertEqual(searchableItem.uniqueIdentifier, "notion:test-123")
        XCTAssertEqual(searchableItem.domainIdentifier, "com.spotlightextender.notion")
        XCTAssertEqual(searchableItem.attributeSet.title, "Test Document")
        XCTAssertEqual(searchableItem.attributeSet.contentDescription, "This is test content for searching")
    }
}

final class SyncResultTests: XCTestCase {
    
    func testSyncResultSuccess() {
        let successResult = SyncResult(
            source: "notion",
            documentsIndexed: 10,
            documentsRemoved: 2,
            duration: 1.5
        )
        
        XCTAssertTrue(successResult.isSuccess)
        
        let failureResult = SyncResult(
            source: "notion",
            documentsIndexed: 0,
            documentsRemoved: 0,
            errors: [SyncError(message: "Connection failed")],
            duration: 0.5
        )
        
        XCTAssertFalse(failureResult.isSuccess)
    }
}

final class ProviderConfigurationTests: XCTestCase {
    
    func testProviderConfigurationCodable() throws {
        let config = ProviderConfiguration(
            identifier: "notion",
            isEnabled: true,
            syncInterval: 600,
            lastSyncDate: Date(),
            settings: ["apiKey": "test-key"]
        )
        
        let encoder = JSONEncoder()
        let data = try encoder.encode(config)
        
        let decoder = JSONDecoder()
        let decoded = try decoder.decode(ProviderConfiguration.self, from: data)
        
        XCTAssertEqual(decoded.identifier, config.identifier)
        XCTAssertEqual(decoded.isEnabled, config.isEnabled)
        XCTAssertEqual(decoded.syncInterval, config.syncInterval)
        XCTAssertEqual(decoded.settings["apiKey"], "test-key")
    }
}

final class SyncErrorTests: XCTestCase {
    
    func testSyncErrorDescription() {
        let error = SyncError(
            message: "Failed to fetch",
            documentId: "doc-123",
            underlyingError: NSError(domain: "Test", code: 500, userInfo: [NSLocalizedDescriptionKey: "Server error"])
        )
        
        let description = error.description
        
        XCTAssertTrue(description.contains("Failed to fetch"))
        XCTAssertTrue(description.contains("doc-123"))
        XCTAssertTrue(description.contains("Server error"))
    }
}

final class ProviderRegistryTests: XCTestCase {
    
    func testProviderRegistration() async {
        let registry = ProviderRegistry()
        let provider = NotionProvider()
        
        await registry.register(provider)
        
        let retrieved = await registry.provider(for: "notion")
        XCTAssertNotNil(retrieved)
        XCTAssertEqual(retrieved?.identifier, "notion")
    }
    
    func testAllProviders() async {
        let registry = ProviderRegistry()
        
        await registry.registerDefaults()
        
        let providers = await registry.allProviders()
        XCTAssertGreaterThanOrEqual(providers.count, 2) // At least Notion and Wiki
    }
}

final class ConfigurationManagerTests: XCTestCase {
    
    func testSaveAndLoad() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let manager = ConfigurationManager(directory: tempDir)
        
        let config = ProviderConfiguration(
            identifier: "test-provider",
            isEnabled: true,
            settings: ["key": "value"]
        )
        
        try manager.save(config)
        
        let loaded = try manager.load(identifier: "test-provider")
        
        XCTAssertNotNil(loaded)
        XCTAssertEqual(loaded?.identifier, "test-provider")
        XCTAssertEqual(loaded?.isEnabled, true)
        XCTAssertEqual(loaded?.settings["key"], "value")
        
        // Cleanup
        try? FileManager.default.removeItem(at: tempDir)
    }
}
