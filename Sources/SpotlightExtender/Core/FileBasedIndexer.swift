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
            // Use Documents/_SpotlightExtender - indexed by Spotlight, unobtrusive naming
            let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            self.indexDirectory = documents.appendingPathComponent("_SpotlightExtender", isDirectory: true)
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
    
    /// Save a single document as an HTML file that redirects to the URL
    /// HTML files are fully indexed by Spotlight and contain searchable content
    private func saveDocument(_ document: IndexableDocument) throws {
        let sourceDir = indexDirectory.appendingPathComponent(document.source, isDirectory: true)
        try FileManager.default.createDirectory(at: sourceDir, withIntermediateDirectories: true)
        
        // Sanitize filename
        let safeTitle = document.title
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: "\\", with: "-")
            .prefix(100)
        
        let filename = "\(safeTitle).html"
        let fileURL = sourceDir.appendingPathComponent(String(filename))
        
        guard let url = document.url else { return }
        
        // Escape HTML content
        let escapedContent = document.content
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\n", with: "<br>\n")
        
        let escapedTitle = document.title
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
        
        // Create HTML that redirects to the URL when opened
        let html = """
        <!DOCTYPE html>
        <html>
        <head>
            <meta charset="UTF-8">
            <meta http-equiv="refresh" content="0; url=\(url.absoluteString)">
            <title>\(escapedTitle)</title>
            <script>window.location.href = "\(url.absoluteString)";</script>
        </head>
        <body>
            <h1>\(escapedTitle)</h1>
            <p><a href="\(url.absoluteString)">Open in Confluence</a></p>
            <p><strong>Source:</strong> \(document.source)</p>
            \(document.author.map { "<p><strong>Author:</strong> \($0)</p>" } ?? "")
            \(document.keywords.isEmpty ? "" : "<p><strong>Keywords:</strong> \(document.keywords.joined(separator: ", "))</p>")
            <hr>
            <div>\(escapedContent)</div>
        </body>
        </html>
        """
        
        try html.write(to: fileURL, atomically: true, encoding: .utf8)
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

