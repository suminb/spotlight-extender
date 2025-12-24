import Foundation
import CoreSpotlight

/// Represents a document that can be indexed in Spotlight
public struct IndexableDocument: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let content: String
    public let url: URL?
    public let source: String
    public let contentType: ContentType
    public let createdAt: Date?
    public let modifiedAt: Date?
    public let author: String?
    public let keywords: [String]
    public let thumbnailURL: URL?
    public let metadata: [String: String]
    
    public enum ContentType: String, Sendable {
        case document = "public.content"
        case text = "public.plain-text"
        case html = "public.html"
        case markdown = "net.daringfireball.markdown"
        case richText = "public.rtf"
        case pdf = "com.adobe.pdf"
        case spreadsheet = "public.spreadsheet"
        case presentation = "public.presentation"
    }
    
    public init(
        id: String,
        title: String,
        content: String,
        url: URL? = nil,
        source: String,
        contentType: ContentType = .document,
        createdAt: Date? = nil,
        modifiedAt: Date? = nil,
        author: String? = nil,
        keywords: [String] = [],
        thumbnailURL: URL? = nil,
        metadata: [String: String] = [:]
    ) {
        self.id = id
        self.title = title
        self.content = content
        self.url = url
        self.source = source
        self.contentType = contentType
        self.createdAt = createdAt
        self.modifiedAt = modifiedAt
        self.author = author
        self.keywords = keywords
        self.thumbnailURL = thumbnailURL
        self.metadata = metadata
    }
    
    /// Convert to Core Spotlight searchable item
    public func toSearchableItem() -> CSSearchableItem {
        let attributeSet = CSSearchableItemAttributeSet(contentType: UTType(contentType.rawValue) ?? .content)
        
        attributeSet.title = title
        attributeSet.contentDescription = content
        attributeSet.textContent = content
        attributeSet.keywords = keywords
        attributeSet.creator = author
        attributeSet.contentCreationDate = createdAt
        attributeSet.contentModificationDate = modifiedAt
        
        if let url = url {
            attributeSet.contentURL = url
            attributeSet.relatedUniqueIdentifier = url.absoluteString
        }
        
        if let thumbnailURL = thumbnailURL {
            attributeSet.thumbnailURL = thumbnailURL
        }
        
        // Add custom metadata using setValue
        for (key, value) in metadata {
            if let customKey = CSCustomAttributeKey(keyName: "com.spotlightextender.\(key)") {
                attributeSet.setValue(value as NSString, forCustomKey: customKey)
            }
        }
        
        // Create unique identifier combining source and document ID
        let uniqueIdentifier = "\(source):\(id)"
        
        return CSSearchableItem(
            uniqueIdentifier: uniqueIdentifier,
            domainIdentifier: "com.spotlightextender.\(source)",
            attributeSet: attributeSet
        )
    }
}

import UniformTypeIdentifiers

