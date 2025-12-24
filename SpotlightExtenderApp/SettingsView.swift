import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettingsView()
                .tabItem {
                    Label("General", systemImage: "gear")
                }
            
            SourcesSettingsView()
                .tabItem {
                    Label("Sources", systemImage: "doc.text.magnifyingglass")
                }
            
            AboutView()
                .tabItem {
                    Label("About", systemImage: "info.circle")
                }
        }
        .frame(width: 500, height: 400)
    }
}

struct GeneralSettingsView: View {
    @AppStorage("launchAtLogin") private var launchAtLogin = false
    @AppStorage("syncInterval") private var syncInterval = 300
    @AppStorage("showNotifications") private var showNotifications = true
    
    var body: some View {
        Form {
            Section {
                Toggle("Launch at Login", isOn: $launchAtLogin)
                
                Picker("Sync Interval", selection: $syncInterval) {
                    Text("1 minute").tag(60)
                    Text("5 minutes").tag(300)
                    Text("15 minutes").tag(900)
                    Text("30 minutes").tag(1800)
                    Text("1 hour").tag(3600)
                }
                
                Toggle("Show Notifications", isOn: $showNotifications)
            }
        }
        .padding()
    }
}

struct SourcesSettingsView: View {
    // Confluence settings
    @AppStorage("confluenceEnabled") private var confluenceEnabled = false
    @State private var confluenceBaseURL = ""
    @State private var confluenceToken = ""
    @State private var confluenceSpaceKeys = ""
    @State private var confluenceTestStatus: TestStatus = .idle
    
    // Notion settings
    @AppStorage("notionEnabled") private var notionEnabled = false
    @State private var notionApiKey = ""
    @State private var notionTestStatus: TestStatus = .idle
    
    enum TestStatus {
        case idle
        case testing
        case success
        case failed(String)
    }
    
    var body: some View {
        Form {
            Section("Confluence Wiki") {
                Toggle("Enable Confluence", isOn: $confluenceEnabled)
                
                if confluenceEnabled {
                    TextField("Server URL", text: $confluenceBaseURL, prompt: Text("https://wiki.company.com"))
                        .textFieldStyle(.roundedBorder)
                    
                    SecureField("Personal Access Token", text: $confluenceToken)
                        .textFieldStyle(.roundedBorder)
                    
                    TextField("Space Keys (optional)", text: $confluenceSpaceKeys, prompt: Text("DEV,DOCS,TEAM"))
                        .textFieldStyle(.roundedBorder)
                    
                    Text("Leave Space Keys empty to sync all accessible spaces")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    HStack {
                        Button("Test Connection") {
                            testConfluenceConnection()
                        }
                        .disabled(confluenceBaseURL.isEmpty || confluenceToken.isEmpty)
                        
                        testStatusView(confluenceTestStatus)
                    }
                }
            }
            
            Section("Notion") {
                Toggle("Enable Notion", isOn: $notionEnabled)
                
                if notionEnabled {
                    SecureField("API Key", text: $notionApiKey)
                        .textFieldStyle(.roundedBorder)
                    
                    Text("Get your API key from notion.so/my-integrations")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    HStack {
                        Button("Test Connection") {
                            testNotionConnection()
                        }
                        .disabled(notionApiKey.isEmpty)
                        
                        testStatusView(notionTestStatus)
                    }
                }
            }
            
            Section {
                Button("Save Configuration") {
                    saveConfiguration()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding()
        .onAppear {
            loadConfiguration()
        }
    }
    
    @ViewBuilder
    private func testStatusView(_ status: TestStatus) -> some View {
        switch status {
        case .idle:
            EmptyView()
        case .testing:
            ProgressView()
                .scaleEffect(0.7)
        case .success:
            Image(systemName: "checkmark.circle.fill")
                .foregroundColor(.green)
        case .failed(let message):
            HStack {
                Image(systemName: "xmark.circle.fill")
                    .foregroundColor(.red)
                Text(message)
                    .font(.caption)
                    .foregroundColor(.red)
            }
        }
    }
    
    private func loadConfiguration() {
        // TODO: Load from ConfigurationManager
    }
    
    private func saveConfiguration() {
        // TODO: Save to ConfigurationManager
        print("Saving configuration...")
        print("Confluence: \(confluenceEnabled), URL: \(confluenceBaseURL)")
        print("Notion: \(notionEnabled)")
    }
    
    private func testConfluenceConnection() {
        confluenceTestStatus = .testing
        
        // TODO: Actually test the connection
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            if confluenceBaseURL.contains("http") {
                confluenceTestStatus = .success
            } else {
                confluenceTestStatus = .failed("Invalid URL")
            }
        }
    }
    
    private func testNotionConnection() {
        notionTestStatus = .testing
        
        // TODO: Actually test the connection
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            notionTestStatus = .success
        }
    }
}

struct AboutView: View {
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "magnifyingglass.circle.fill")
                .font(.system(size: 64))
                .foregroundColor(.accentColor)
            
            Text("SpotlightExtender")
                .font(.title)
                .fontWeight(.bold)
            
            Text("Version 0.1.0")
                .foregroundColor(.secondary)
            
            Text("Index documents from Notion, company wikis, and more in Spotlight.")
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            
            Spacer()
            
            Link("View on GitHub", destination: URL(string: "https://github.com/yourusername/spotlight-extender")!)
                .buttonStyle(.link)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

#Preview {
    SettingsView()
}

