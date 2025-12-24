import SwiftUI
import AppKit

/// Menu bar application for SpotlightExtender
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
    private var syncController: SyncController?
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Hide from dock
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
        
        menu.addItem(NSMenuItem(title: "SpotlightExtender", action: nil, keyEquivalent: ""))
        menu.addItem(NSMenuItem.separator())
        
        let syncNowItem = NSMenuItem(title: "Sync Now", action: #selector(syncNow), keyEquivalent: "s")
        syncNowItem.target = self
        menu.addItem(syncNowItem)
        
        menu.addItem(NSMenuItem.separator())
        
        let statusItem = NSMenuItem(title: "Status: Idle", action: nil, keyEquivalent: "")
        statusItem.tag = 100 // Tag for updating later
        menu.addItem(statusItem)
        
        let lastSyncItem = NSMenuItem(title: "Last sync: Never", action: nil, keyEquivalent: "")
        lastSyncItem.tag = 101
        menu.addItem(lastSyncItem)
        
        menu.addItem(NSMenuItem.separator())
        
        let settingsItem = NSMenuItem(title: "Settings...", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)
        
        menu.addItem(NSMenuItem.separator())
        
        let quitItem = NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quitItem)
        
        self.statusItem.menu = menu
    }
    
    private func setupSyncController() {
        syncController = SyncController()
        
        // Start periodic sync
        Task {
            await syncController?.startPeriodicSync(interval: 300)
        }
    }
    
    @objc private func syncNow() {
        Task {
            updateStatus("Syncing...")
            await syncController?.syncAll()
            updateStatus("Idle")
            updateLastSync()
        }
    }
    
    @objc private func openSettings() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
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
}

/// Controller for sync operations in the menu bar app
actor SyncController {
    private var syncTask: Task<Void, Never>?
    
    func startPeriodicSync(interval: TimeInterval) {
        syncTask?.cancel()
        
        syncTask = Task {
            while !Task.isCancelled {
                await syncAll()
                try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
            }
        }
    }
    
    func stopPeriodicSync() {
        syncTask?.cancel()
        syncTask = nil
    }
    
    func syncAll() async {
        // TODO: Integrate with SpotlightExtender library
        // This would import and use the library when properly linked
        print("Syncing all sources...")
    }
}

