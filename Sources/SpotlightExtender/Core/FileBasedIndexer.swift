import Foundation
import Logging

/// Alternative indexer that saves documents as local files for Spotlight to index naturally
public actor FileBasedIndexer {
    private let indexDirectory: URL
    private let logger = Logger(label: "com.spotlightextender.fileindexer")
    
    public init(directory: URL? = nil) {
        if let dir = directory {
            self.indexDirectory = dir
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            self.indexDirectory = appSupport.appendingPathComponent("SpotlightExtender/IndexedDocuments", isDirectory: true)
        }
    }
    
    /// Ensure index directory exists
    private func ensureDirectoryExists() throws {
        try FileManager.default.createDirectory(at: indexDirectory, withIntermediateDirectories: true)
    }
    
    /// Index documents by saving them as files
    public func indexDocuments(_ documents: [IndexableDocument]) async throws {
        guard !documents.isEmpty else {
            logger.debug("No documents to index")
            return
        }
        
        try ensureDirectoryExists()
        
        logger.info("Indexing documents as files", metadata: [
            "count": .stringConvertible(documents.count),
            "directory": .string(indexDirectory.path)
        ])
        
        for document in documents {
            try saveDocument(document)
        }
        
        logger.info("Successfully indexed documents", metadata: [
            "count": .stringConvertible(documents.count)
        ])
    }
    
    /// Save a single document as a file
    private func saveDocument(_ document: IndexableDocument) throws {
        let sourceDir = indexDirectory.appendingPathComponent(document.source, isDirectory: true)
        try FileManager.default.createDirectory(at: sourceDir, withIntermediateDirectories: true)
        
        // Create a .webloc file that opens the URL when double-clicked
        let safeTitle = document.title
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .prefix(100)
        
        let filename = "\(safeTitle).webloc"
        let fileURL = sourceDir.appendingPathComponent(String(filename))
        
        // Create webloc plist content
        if let url = document.url {
            let weblocContent: [String: Any] = ["URL": url.absoluteString]
            let plistData = try PropertyListSerialization.data(fromPropertyList: weblocContent, format: .xml, options: 0)
            try plistData.write(to: fileURL)
        }
        
        // Also create a text file with the content for full-text search
        let textFilename = "\(safeTitle).txt"
        let textFileURL = sourceDir.appendingPathComponent(String(textFilename))
        
        var textContent = """
        \(document.title)
        
        Source: \(document.source)
        """
        
        if let url = document.url {
            textContent += "\nURL: \(url.absoluteString)"
        }
        
        if let author = document.author {
            textContent += "\nAuthor: \(author)"
        }
        
        if !document.keywords.isEmpty {
            textContent += "\nKeywords: \(document.keywords.joined(separator: ", "))"
        }
        
        textContent += "\n\n---\n\n\(document.content)"
        
        try textContent.write(to: textFileURL, atomically: true, encoding: .utf8)
        
        // Set Spotlight comment for the file
        setSpotlightComment(for: textFileURL, comment: document.title)
    }
    
    /// Set Spotlight comment (kMDItemFinderComment) for a file
    private func setSpotlightComment(for url: URL, comment: String) {
        // Use xattr to set the comment
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/xattr")
        process.arguments = [
            "-w",
            "com.apple.metadata:kMDItemFinderComment",
            comment,
            url.path
        ]
        try? process.run()
        process.waitUntilExit()
    }
    
    /// Remove all documents from a specific source
    public func removeAllDocuments(from source: String) throws {
        let sourceDir = indexDirectory.appendingPathComponent(source, isDirectory: true)
        
        if FileManager.default.fileExists(atPath: sourceDir.path) {
            try FileManager.default.removeItem(at: sourceDir)
            logger.info("Removed all documents from source", metadata: [
                "source": .string(source)
            ])
        }
    }
    
    /// Remove all indexed documents
    public func removeAllDocuments() throws {
        if FileManager.default.fileExists(atPath: indexDirectory.path) {
            try FileManager.default.removeItem(at: indexDirectory)
            logger.info("Removed all indexed documents")
        }
    }
    
    /// Get the index directory path
    public func getIndexPath() -> String {
        return indexDirectory.path
    }
}

