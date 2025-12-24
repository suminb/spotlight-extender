import Foundation

/// Result of a sync operation from a source provider
public struct SyncResult: Sendable {
    public let source: String
    public let documentsIndexed: Int
    public let documentsRemoved: Int
    public let errors: [SyncError]
    public let duration: TimeInterval
    public let timestamp: Date
    
    public var isSuccess: Bool {
        errors.isEmpty
    }
    
    public init(
        source: String,
        documentsIndexed: Int,
        documentsRemoved: Int,
        errors: [SyncError] = [],
        duration: TimeInterval,
        timestamp: Date = Date()
    ) {
        self.source = source
        self.documentsIndexed = documentsIndexed
        self.documentsRemoved = documentsRemoved
        self.errors = errors
        self.duration = duration
        self.timestamp = timestamp
    }
}

/// Errors that can occur during sync
public struct SyncError: Error, Sendable {
    public let message: String
    public let documentId: String?
    public let underlyingError: String?
    
    public init(message: String, documentId: String? = nil, underlyingError: Error? = nil) {
        self.message = message
        self.documentId = documentId
        self.underlyingError = underlyingError?.localizedDescription
    }
}

extension SyncError: CustomStringConvertible {
    public var description: String {
        var desc = message
        if let docId = documentId {
            desc += " (document: \(docId))"
        }
        if let underlying = underlyingError {
            desc += " - \(underlying)"
        }
        return desc
    }
}

