import Foundation

/// Utility for extracting plain text from HTML content
public struct HTMLTextExtractor {
    
    /// Extract plain text from HTML, removing all tags and decoding entities
    /// - Parameter html: HTML string
    /// - Returns: Plain text content
    public static func extractText(from html: String) -> String {
        guard !html.isEmpty else { return "" }
        
        var text = html
        
        // Remove script and style tags with their content
        text = text.replacingOccurrences(
            of: "<script[^>]*>.*?</script>",
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )
        text = text.replacingOccurrences(
            of: "<style[^>]*>.*?</style>",
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )
        
        // Replace block-level tags with newlines
        let blockTags = ["</p>", "</div>", "</h1>", "</h2>", "</h3>", "</h4>", "</h5>", "</h6>",
                         "</li>", "</tr>", "</table>", "<br>", "<br/>", "<br />"]
        for tag in blockTags {
            text = text.replacingOccurrences(of: tag, with: "\n", options: .caseInsensitive)
        }
        
        // Remove all remaining HTML tags
        text = text.replacingOccurrences(
            of: "<[^>]+>",
            with: "",
            options: .regularExpression
        )
        
        // Decode HTML entities
        text = decodeHTMLEntities(text)
        
        // Clean up whitespace
        text = text.replacingOccurrences(
            of: "[ \\t]+",
            with: " ",
            options: .regularExpression
        )
        text = text.replacingOccurrences(
            of: "\\n[ \\t]+",
            with: "\n",
            options: .regularExpression
        )
        text = text.replacingOccurrences(
            of: "\\n{3,}",
            with: "\n\n",
            options: .regularExpression
        )
        
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    /// Decode common HTML entities
    private static func decodeHTMLEntities(_ text: String) -> String {
        let entities: [String: String] = [
            "&amp;": "&",
            "&lt;": "<",
            "&gt;": ">",
            "&quot;": "\"",
            "&apos;": "'",
            "&#39;": "'",
            "&nbsp;": " ",
            "&ndash;": "\u{2013}", // en-dash
            "&mdash;": "\u{2014}", // em-dash
            "&lsquo;": "\u{2018}", // left single quote
            "&rsquo;": "\u{2019}", // right single quote
            "&ldquo;": "\u{201C}", // left double quote
            "&rdquo;": "\u{201D}", // right double quote
            "&hellip;": "\u{2026}", // ellipsis
            "&copy;": "\u{00A9}", // copyright
            "&reg;": "\u{00AE}", // registered
            "&trade;": "\u{2122}", // trademark
            "&bull;": "\u{2022}", // bullet
            "&middot;": "\u{00B7}" // middle dot
        ]
        
        var result = text
        for (entity, replacement) in entities {
            result = result.replacingOccurrences(of: entity, with: replacement)
        }
        
        // Decode numeric entities like &#123; or &#x7B;
        result = decodeNumericEntities(result)
        
        return result
    }
    
    /// Decode numeric HTML entities (decimal and hexadecimal)
    private static func decodeNumericEntities(_ text: String) -> String {
        var result = text
        
        // Decimal entities: &#123;
        let decimalPattern = "&#(\\d+);"
        if let regex = try? NSRegularExpression(pattern: decimalPattern) {
            let matches = regex.matches(in: result, range: NSRange(result.startIndex..., in: result))
            for match in matches.reversed() {
                if let range = Range(match.range(at: 1), in: result),
                   let codePoint = Int(result[range]),
                   let scalar = Unicode.Scalar(codePoint) {
                    let char = String(Character(scalar))
                    if let fullRange = Range(match.range, in: result) {
                        result.replaceSubrange(fullRange, with: char)
                    }
                }
            }
        }
        
        // Hexadecimal entities: &#x7B;
        let hexPattern = "&#x([0-9A-Fa-f]+);"
        if let regex = try? NSRegularExpression(pattern: hexPattern) {
            let matches = regex.matches(in: result, range: NSRange(result.startIndex..., in: result))
            for match in matches.reversed() {
                if let range = Range(match.range(at: 1), in: result),
                   let codePoint = Int(result[range], radix: 16),
                   let scalar = Unicode.Scalar(codePoint) {
                    let char = String(Character(scalar))
                    if let fullRange = Range(match.range, in: result) {
                        result.replaceSubrange(fullRange, with: char)
                    }
                }
            }
        }
        
        return result
    }
}

