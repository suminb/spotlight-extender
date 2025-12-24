import Foundation
import CoreSpotlight
import Logging

/// Main indexer that manages the Spotlight index
public actor SpotlightIndexer {
    private let searchableIndex: CSSearchableIndex
    private let logger = Logger(label: "com.spotlightextender.indexer")
    
    /// Domain identifier prefix for all indexed items
    public static let domainPrefix = "com.spotlightextender"
    
    public init(indexName: String? = nil) {
        if let name = indexName {
            self.searchableIndex = CSSearchableIndex(name: name)
        } else {
            self.searchableIndex = CSSearchableIndex.default()
        }
    }
    
    /// Index a batch of documents
    /// - Parameter documents: Documents to index
    public func indexDocuments(_ documents: [IndexableDocument]) async throws {
        guard !documents.isEmpty else {
            logger.debug("No documents to index")
            return
        }
        
        let searchableItems = documents.map { $0.toSearchableItem() }
        
        logger.info("Indexing documents", metadata: [
            "count": .stringConvertible(documents.count)
        ])
        
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            searchableIndex.indexSearchableItems(searchableItems) { error in
                if let error = error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
        
        logger.info("Successfully indexed documents", metadata: [
            "count": .stringConvertible(documents.count)
        ])
    }
    
    /// Remove documents by their IDs
    /// - Parameters:
    ///   - ids: Document IDs to remove
    ///   - source: Source identifier (used to construct full identifiers)
    public func removeDocuments(ids: [String], source: String) async throws {
        guard !ids.isEmpty else { return }
        
        let identifiers = ids.map { "\(source):\($0)" }
        
        logger.info("Removing documents", metadata: [
            "count": .stringConvertible(ids.count),
            "source": .string(source)
        ])
        
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            searchableIndex.deleteSearchableItems(withIdentifiers: identifiers) { error in
                if let error = error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }
    
    /// Remove all documents from a specific source
    /// - Parameter source: Source identifier
    public func removeAllDocuments(from source: String) async throws {
        let domainIdentifier = "\(Self.domainPrefix).\(source)"
        
        logger.info("Removing all documents from source", metadata: [
            "source": .string(source),
            "domain": .string(domainIdentifier)
        ])
        
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            searchableIndex.deleteSearchableItems(withDomainIdentifiers: [domainIdentifier]) { error in
                if let error = error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }
    
    /// Remove all indexed documents from all sources
    public func removeAllDocuments() async throws {
        logger.warning("Removing ALL indexed documents")
        
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            searchableIndex.deleteAllSearchableItems { error in
                if let error = error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }
    
    /// Check if indexing is available on this system
    public static func isIndexingAvailable() -> Bool {
        return CSSearchableIndex.isIndexingAvailable()
    }
}

