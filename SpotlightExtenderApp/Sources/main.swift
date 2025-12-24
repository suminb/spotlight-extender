import SwiftUI
import AppKit
import SpotlightExtender
import CoreSpotlight

@main
struct SpotlightExtenderApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    var body: some Scene {
        Settings {
            SettingsView()
        }
    }
}

class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var syncController: SyncController!
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Hide from dock - run as menu bar only
        NSApp.setActivationPolicy(.accessory)
        
        setupStatusItem()
        setupSyncController()
    }
    
    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "magnifyingglass.circle", accessibilityDescription: "SpotlightExtender")
        }
        
        let menu = NSMenu()
        
        let titleItem = NSMenuItem(title: "SpotlightExtender", action: nil, keyEquivalent: "")
        titleItem.isEnabled = false
        menu.addItem(titleItem)
        menu.addItem(NSMenuItem.separator())
        
        let syncNowItem = NSMenuItem(title: "Sync Now", action: #selector(syncNow), keyEquivalent: "s")
        syncNowItem.target = self
        menu.addItem(syncNowItem)
        
        menu.addItem(NSMenuItem.separator())
        
        let statusMenuItem = NSMenuItem(title: "Status: Idle", action: nil, keyEquivalent: "")
        statusMenuItem.tag = 100
        menu.addItem(statusMenuItem)
        
        let lastSyncItem = NSMenuItem(title: "Last sync: Never", action: nil, keyEquivalent: "")
        lastSyncItem.tag = 101
        menu.addItem(lastSyncItem)
        
        let indexedCountItem = NSMenuItem(title: "Indexed: 0 documents", action: nil, keyEquivalent: "")
        indexedCountItem.tag = 102
        menu.addItem(indexedCountItem)
        
        menu.addItem(NSMenuItem.separator())
        
        let openFolderItem = NSMenuItem(title: "Open Index Folder...", action: #selector(openIndexFolder), keyEquivalent: "o")
        openFolderItem.target = self
        menu.addItem(openFolderItem)
        
        menu.addItem(NSMenuItem.separator())
        
        let quitItem = NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quitItem)
        
        statusItem.menu = menu
    }
    
    private func setupSyncController() {
        syncController = SyncController()
        
        // Start periodic sync (every 5 minutes)
        Task {
            await syncController.startPeriodicSync(interval: 300)
        }
    }
    
    @objc private func syncNow() {
        Task {
            await MainActor.run {
                updateStatus("Syncing...")
            }
            
            let count = await syncController.syncAll()
            
            await MainActor.run {
                updateStatus("Idle")
                updateLastSync()
                updateIndexedCount(count)
            }
        }
    }
    
    @objc private func openIndexFolder() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let indexDir = appSupport.appendingPathComponent("SpotlightExtender/IndexedDocuments", isDirectory: true)
        
        // Create directory if it doesn't exist
        try? FileManager.default.createDirectory(at: indexDir, withIntermediateDirectories: true)
        
        NSWorkspace.shared.open(indexDir)
    }
    
    private func updateStatus(_ status: String) {
        if let item = statusItem.menu?.item(withTag: 100) {
            item.title = "Status: \(status)"
        }
    }
    
    private func updateLastSync() {
        if let item = statusItem.menu?.item(withTag: 101) {
            let formatter = DateFormatter()
            formatter.dateStyle = .short
            formatter.timeStyle = .short
            item.title = "Last sync: \(formatter.string(from: Date()))"
        }
    }
    
    private func updateIndexedCount(_ count: Int) {
        if let item = statusItem.menu?.item(withTag: 102) {
            item.title = "Indexed: \(count) documents"
        }
    }
    
    // Handle Spotlight continuation (when user clicks a search result)
    func application(_ application: NSApplication, continue userActivity: NSUserActivity, restorationHandler: @escaping ([NSUserActivityRestoring]) -> Void) -> Bool {
        if userActivity.activityType == CSSearchableItemActionType {
            if let identifier = userActivity.userInfo?[CSSearchableItemActivityIdentifier] as? String {
                // identifier format: "source:pageId"
                print("User clicked search result: \(identifier)")
                
                // Try to open the URL from the indexed document
                // The URL is stored in the searchable item
                if let urlString = userActivity.userInfo?["kCSSearchableItemContentURL"] as? String,
                   let url = URL(string: urlString) {
                    NSWorkspace.shared.open(url)
                }
            }
            return true
        }
        return false
    }
}

// MARK: - Sync Controller

actor SyncController {
    private var syncTask: Task<Void, Never>?
    private var totalIndexed: Int = 0
    
    func startPeriodicSync(interval: TimeInterval) {
        syncTask?.cancel()
        
        syncTask = Task {
            while !Task.isCancelled {
                _ = await syncAll()
                try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
            }
        }
    }
    
    func stopPeriodicSync() {
        syncTask?.cancel()
        syncTask = nil
    }
    
    func syncAll() async -> Int {
        print("Starting sync...")
        
        let fileIndexer = FileBasedIndexer()
        let registry = ProviderRegistry()
        await registry.registerDefaults()
        
        let configManager = ConfigurationManager()
        try? await configManager.loadAndApply(to: registry)
        
        var totalCount = 0
        
        for provider in await registry.enabledProviders() {
            do {
                let config = await registry.configuration(for: provider.identifier)
                let documents = try await provider.fetchDocuments(since: config?.lastSyncDate)
                try await fileIndexer.indexDocuments(documents)
                totalCount += documents.count
                print("Synced \(documents.count) documents from \(provider.identifier)")
            } catch {
                print("Error syncing \(provider.identifier): \(error)")
            }
        }
        
        totalIndexed = totalCount
        return totalCount
    }
    
    func getIndexedCount() -> Int {
        return totalIndexed
    }
}

// MARK: - Settings View

struct SettingsView: View {
    @AppStorage("syncInterval") private var syncInterval = 300
    
    var body: some View {
        Form {
            Section("Sync Settings") {
                Picker("Sync Interval", selection: $syncInterval) {
                    Text("1 minute").tag(60)
                    Text("5 minutes").tag(300)
                    Text("15 minutes").tag(900)
                    Text("30 minutes").tag(1800)
                    Text("1 hour").tag(3600)
                }
            }
            
            Section("About") {
                Text("SpotlightExtender v0.1.0")
                Text("Index Confluence and other sources for Spotlight search")
                    .foregroundColor(.secondary)
            }
        }
        .padding()
        .frame(width: 350, height: 200)
    }
}

