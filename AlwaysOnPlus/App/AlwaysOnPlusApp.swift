import AlwaysOnCore
import SwiftUI
import UniformTypeIdentifiers
import UIKit
import Darwin

@main
struct AlwaysOnPlusApp: App {
    @AppStorage("appearance") private var appearance = "System"

    var body: some Scene {
        WindowGroup {
            Dashboard(appearance: $appearance)
                .preferredColorScheme(appearance == "Dark" ? .dark : appearance == "Light" ? .light : nil)
        }
    }
}

private struct Dashboard: View {
    @Binding var appearance: String
    @Environment(\.scenePhase) private var phase
    @State private var battery = "Unavailable"
    @State private var fields: [ConfigurationField] = []
    @State private var snapshots: [UUID] = []
    @State private var selected: UUID?
    @State private var importing = false
    @State private var exporting = false
    @State private var export = ExportFile(data: Data())
    @State private var exportName = "AlwaysOnPlus-Report.txt"
    @State private var exportType: UTType = .plainText
    @State private var events: [String] = []
    @State private var failure: String?
    @State private var deleting: UUID?

    private let device: Compatibility = {
        var system = utsname()
        uname(&system)
        let model = withUnsafeBytes(of: &system.machine) { bytes in
            String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
        }
        let build = "kern.osversion".withCString { name -> String in
            var length = 0
            guard sysctlbyname(name, nil, &length, nil, 0) == 0, (1...128).contains(length) else {
                return "Unavailable"
            }
            var buffer = [CChar](repeating: 0, count: length)
            guard sysctlbyname(name, &buffer, &length, nil, 0) == 0, buffer.last == 0 else {
                return "Unavailable"
            }
            return String(cString: buffer)
        }
        #if targetEnvironment(simulator)
        let simulator = true
        #else
        let simulator = false
        #endif
        return Compatibility(identifier: model, version: UIDevice.current.systemVersion,
                             build: build, simulator: simulator)
    }()

    private var store: SnapshotStore {
        SnapshotStore(directory: URL.applicationSupportDirectory.appendingPathComponent("Snapshots", isDirectory: true))
    }

    var body: some View {
        TabView {
            NavigationStack { overview }
                .tabItem { Label("Overview", systemImage: "square.grid.2x2") }
            NavigationStack { display }
                .tabItem { Label("Display", systemImage: "sun.max") }
            NavigationStack { configuration }
                .tabItem { Label("Configuration", systemImage: "doc.text.magnifyingglass") }
            NavigationStack { diagnostics }
                .tabItem { Label("Diagnostics", systemImage: "waveform.path.ecg") }
            NavigationStack { settings }
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .task {
            UIDevice.current.isBatteryMonitoringEnabled = true
            refreshBattery()
            perform { snapshots = try store.list() }
        }
        .onChange(of: phase) { _, value in
            if value == .active { refreshBattery() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.batteryLevelDidChangeNotification)) { _ in
            refreshBattery()
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.propertyList]) { result in
            perform { try importSnapshot(result.get()) }
        }
        .fileExporter(isPresented: $exporting, document: export, contentType: exportType, defaultFilename: exportName) { result in
            perform {
                _ = try result.get()
                record("Export completed.")
            }
        }
        .alert("Operation failed", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("OK", role: .cancel) { failure = nil }
        } message: { Text(failure ?? "") }
        .confirmationDialog("Delete this local snapshot?", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }
        ), titleVisibility: .visible, presenting: deleting) { id in
            Button("Delete snapshot", role: .destructive) {
                deleting = nil
                perform {
                    try store.delete(id)
                    snapshots.removeAll { $0 == id }
                    if selected == id { selected = nil; fields = [] }
                    record("Local snapshot deleted.")
                }
            }
        }
    }

    private var overview: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Image(systemName: "iphone")
                        .font(.largeTitle.weight(.light))
                        .foregroundStyle(.teal)
                        .accessibilityHidden(true)
                    Text(device.model).font(.title2.bold())
                    Text(device.nativeAOD.rawValue).foregroundStyle(.secondary)
                }
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .listRowBackground(Rectangle().fill(.regularMaterial))
            }
            Section("Device") {
                LabeledContent("Product identifier", value: device.identifier)
                LabeledContent("iOS", value: device.version)
                LabeledContent("OS build", value: device.build)
                LabeledContent("Battery", value: battery)
                LabeledContent("Local snapshots", value: String(snapshots.count))
            }
        }
        .navigationTitle("AlwaysOn+")
    }

    private var display: some View {
        List {
            Section("Native Always-On Display") {
                LabeledContent("Model support", value: device.nativeAOD.rawValue)
                Text(device.nativeAOD == .documented
                     ? "Manage Always-On Display, wallpaper and notifications in Settings → Display & Brightness → Always On Display."
                     : "Native Always-On Display controls require a model with documented Apple support.")
                Label("Live display state unavailable to this app", systemImage: "info.circle")
            }
            Section("Modification preview") {
                Label("System writes blocked", systemImage: "lock")
                Text("This device and build have no verified configuration write path in AlwaysOn+. Applying and restoring system display settings are unavailable.")
            }
            Link("Apple’s Always-On Display guide", destination: URL(string: "https://support.apple.com/en-ie/guide/iphone/iph7117338a8/ios")!)
        }
        .navigationTitle("Display")
    }

    @State private var query = ""

    private var configuration: some View {
        List {
            Section("Imported property lists") {
                Button("Inspect and save a plist", systemImage: "square.and.arrow.down") {
                    importing = true
                }
                Text("Import a file you already have. The inspector shows its top-level keys and types. File provenance and device compatibility are unverified.")
                    .foregroundStyle(.secondary)
            }
            Section("Local snapshots") {
                ForEach(snapshots, id: \.self) { id in
                    Button {
                        perform { try inspect(id) }
                    } label: {
                        Label(id.uuidString, systemImage: selected == id ? "checkmark.circle.fill" : "doc")
                            .font(.subheadline)
                            .lineLimit(1)
                    }
                    .swipeActions {
                        Button(role: .destructive) { deleting = id } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
                if let selected {
                    Button("Verify and export original", systemImage: "square.and.arrow.up") {
                        perform {
                            let bytes = try store.load(selected).verifiedOriginal()
                            prepareExport(bytes, name: "Original-\(selected.uuidString).plist", type: .propertyList)
                        }
                    }
                }
            }
            if selected != nil {
                Section("Validated dictionary") {
                    ForEach(fields.filter { query.isEmpty || $0.path.localizedCaseInsensitiveContains(query) }) { field in
                        LabeledContent(field.path, value: field.kind)
                    }
                    if fields.isEmpty { Text("Empty dictionary").foregroundStyle(.secondary) }
                }
            }
        }
        .searchable(text: $query, prompt: "Filter keys")
        .navigationTitle("Configuration")
    }

    private var diagnostics: some View {
        List {
            Section("Compatibility report") {
                LabeledContent("iOS build", value: device.build)
                LabeledContent("System configuration", value: "Write blocked")
                Button("Export diagnostic report", systemImage: "square.and.arrow.up") {
                    let report = [
                        "AlwaysOn+ diagnostic report",
                        "Model: \(device.model) (\(device.identifier))",
                        "iOS: \(device.version) (\(device.build))",
                        "Apple AOD support: \(device.nativeAOD.rawValue)",
                        "System writes: blocked",
                        "Battery: \(battery)",
                        "Local snapshots: \(snapshots.count)"
                    ] + events
                    prepareExport(Data(report.joined(separator: "\n").utf8), name: "AlwaysOnPlus-Report.txt", type: .plainText)
                }
            }
            Section("Session log") {
                if events.isEmpty { Text("No operations yet").foregroundStyle(.secondary) }
                ForEach(events.indices.reversed(), id: \.self) { index in
                    Text(events[index]).font(.footnote)
                }
            }
        }
        .navigationTitle("Diagnostics")
    }

    private var settings: some View {
        List {
            Section("Appearance") {
                Picker("Theme", selection: $appearance) {
                    ForEach(["System", "Light", "Dark"], id: \.self) { Text($0) }
                }
            }
            Section("Backup and recovery") {
                Text("Manage imported snapshots on the Configuration tab. For whole-device backup and restore, use Apple Devices on Windows.")
                Link("Apple backup and restore instructions", destination: URL(string: "https://support.apple.com/en-us/108967")!)
                Link("Restore an Apple Devices backup", destination: URL(string: "https://support.apple.com/en-us/118105")!)
            }
            Section("About") {
                LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Development")
                LabeledContent("Open-source license", value: "MIT")
                Link("Source and upstream research", destination: URL(string: "https://github.com/ItzNotMe-Creator/sideloady-build/tree/alwayson-plus/AlwaysOnPlus")!)
                Text("Experimental system modifications are unavailable.")
            }
        }
        .navigationTitle("Settings")
    }

    private func importSnapshot(_ url: URL) throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let original = try handle.read(upToCount: Configuration.maxBytes + 1) ?? Data()
        let snapshot = try Snapshot(original: original)
        try store.save(snapshot)
        snapshots.append(snapshot.id)
        try inspect(snapshot.id)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        record("Imported a plist and saved its original bytes.")
    }

    private func inspect(_ id: UUID) throws {
        let original = try store.load(id).verifiedOriginal()
        fields = try Configuration.inspect(original)
        selected = id
        query = ""
        record("Verified original SHA-256 and plist structure.")
    }

    private func prepareExport(_ data: Data, name: String, type: UTType) {
        export = ExportFile(data: data)
        exportName = name
        exportType = type
        exporting = true
    }

    private func perform(_ action: () throws -> Void) {
        do { try action() } catch {
            failure = error.localizedDescription
            record("An operation failed. \((error as? ConfigurationError)?.localizedDescription ?? "See the in-app error.")")
        }
    }

    private func record(_ message: String) {
        events.append("\(Date().formatted(date: .omitted, time: .standard)) · \(message)")
        if events.count > 100 { events.removeFirst() }
    }

    private func refreshBattery() {
        let level = UIDevice.current.batteryLevel
        battery = level < 0 ? "Unavailable" : level.formatted(.percent.precision(.fractionLength(0)))
    }
}

private struct ExportFile: FileDocument {
    static var readableContentTypes: [UTType] { [.plainText, .propertyList] }

    let data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
