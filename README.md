# SpotlightExtender

A macOS Spotlight plugin that indexes documents from external sources like Notion, company wikis, and more.

## Overview

SpotlightExtender uses Apple's Core Spotlight framework to add documents from external sources to your Mac's Spotlight index. This means you can search for your Notion pages, wiki articles, and other documents directly from Spotlight (⌘ + Space).

## Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                     SpotlightExtender                           │
├─────────────────────────────────────────────────────────────────┤
│                                                                 │
│  ┌─────────────┐    ┌──────────────┐    ┌───────────────────┐  │
│  │   Sources   │───▶│  SyncManager │───▶│ SpotlightIndexer  │  │
│  │  (Notion,   │    │              │    │  (Core Spotlight) │  │
│  │   Wiki...)  │    └──────────────┘    └───────────────────┘  │
│  └─────────────┘             │                    │             │
│        ▲                     ▼                    ▼             │
│        │            ┌──────────────┐      ┌─────────────┐      │
│        │            │   Provider   │      │   macOS     │      │
│        └────────────│   Registry   │      │  Spotlight  │      │
│                     └──────────────┘      └─────────────┘      │
│                                                                 │
└─────────────────────────────────────────────────────────────────┘
```

## Components

### Swift Package (Library)

- **SpotlightExtender**: Core library with indexing capabilities
  - `SpotlightIndexer`: Manages Core Spotlight index
  - `SourceProvider`: Protocol for document sources
  - `SyncManager`: Orchestrates sync operations
  - `ProviderRegistry`: Manages provider plugins

### CLI Tool

- **spotlight-sync**: Command-line tool for syncing and management

### Menu Bar App

- **SpotlightExtenderApp**: Background app with menu bar UI

## Installation

### Building from Source

```bash
# Clone the repository
git clone https://github.com/yourusername/spotlight-extender.git
cd spotlight-extender

# Build the Swift package
swift build

# Run the CLI tool
swift run spotlight-sync --help
```

### Building the Menu Bar App

Open `SpotlightExtenderApp` in Xcode and build, or use:

```bash
# Create Xcode project for the app
xcodebuild -scheme SpotlightExtenderApp build
```

## Usage

### Configure Sources

#### Confluence Wiki

```bash
# Configure Confluence with Personal Access Token
spotlight-sync configure confluence \
  --base-url "https://wiki.company.com" \
  --token "your-personal-access-token" \
  --enable

# Configure with specific spaces only
spotlight-sync configure confluence \
  --base-url "https://wiki.company.com" \
  --token "your-pat" \
  --space-keys "DEV,DOCS,TEAM" \
  --enable

# Configure and test the connection
spotlight-sync configure confluence \
  --base-url "https://wiki.company.com" \
  --token "your-pat" \
  --enable \
  --test
```

**Getting a Personal Access Token (PAT):**

1. Log into your Confluence instance
2. Go to **Profile** → **Personal Access Tokens**
3. Click **Create token**
4. Give it a name (e.g., "SpotlightExtender")
5. Copy the generated token

#### Notion

```bash
# Configure Notion
spotlight-sync configure notion \
  --api-key "your-notion-api-key" \
  --enable
```

### Sync Documents

```bash
# Sync all enabled sources
spotlight-sync sync

# Sync specific source
spotlight-sync sync --source notion

# Run in daemon mode (continuous sync)
spotlight-sync sync --daemon --interval 300
```

### Check Status

```bash
spotlight-sync status
```

### Clear Index

```bash
# Clear documents from a specific source
spotlight-sync clear --source notion

# Clear ALL indexed documents
spotlight-sync clear --all
```

## Adding Custom Providers

Create a new provider by implementing the `SourceProvider` protocol:

```swift
import SpotlightExtender

public actor MyCustomProvider: SourceProvider {
    public nonisolated let identifier = "my-custom-source"
    public nonisolated let displayName = "My Custom Source"
    
    public nonisolated var isConfigured: Bool { /* ... */ }
    
    public func configure(settings: [String: Any]) async throws {
        // Setup your API client
    }
    
    public func fetchDocuments(since: Date?) async throws -> [IndexableDocument] {
        // Fetch and return documents from your source
        return [
            IndexableDocument(
                id: "doc-1",
                title: "My Document",
                content: "Document content for indexing",
                url: URL(string: "https://myservice.com/doc/1"),
                source: identifier
            )
        ]
    }
    
    public func fetchDocument(id: String) async throws -> IndexableDocument? {
        // Fetch single document
    }
    
    public func getDeletedDocumentIds(since: Date?) async throws -> [String] {
        // Return IDs of deleted documents
    }
    
    public func validateConfiguration() async throws -> Bool {
        // Test your configuration
    }
}
```

Register your provider:

```swift
let registry = ProviderRegistry()
await registry.register(MyCustomProvider())
```

## Supported Sources

### Confluence Wiki
- Indexes pages from Confluence Server/Data Center
- Uses Personal Access Token (PAT) authentication
- Supports filtering by specific space keys
- Extracts plain text from HTML content for better search
- Incremental sync based on last modified date

### Notion
- Indexes pages from your Notion workspace
- Requires Notion Integration API key
- Supports incremental sync

### Other Wikis
- MediaWiki, GitBook support planned
- Generic wiki provider available for custom implementations

## Configuration

Configuration files are stored in:
```
~/Library/Application Support/SpotlightExtender/
```

Each provider has its own JSON configuration file.

## Requirements

- macOS 13.0 or later
- Swift 5.9 or later
- Xcode 15+ (for building)

## Privacy

SpotlightExtender:
- Only indexes document titles and content you have access to
- Stores API keys securely in Application Support
- Does not send data to any third-party services
- All data stays on your Mac

## Troubleshooting

### Spotlight not showing results

1. Check if indexing is available: `spotlight-sync status`
2. Verify your provider is configured: `spotlight-sync status`
3. Try rebuilding the index: `spotlight-sync clear --all` then `spotlight-sync sync`

### API errors

- Verify your API keys are correct
- Check network connectivity
- Review logs in Console.app (filter by "spotlightextender")

## License

MIT License - see LICENSE file for details.

## Contributing

Contributions are welcome! Please read CONTRIBUTING.md for guidelines.

