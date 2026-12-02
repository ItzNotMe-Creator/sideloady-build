import CryptoKit
import Foundation

public enum ConfigurationError: LocalizedError {
    case size, format, root, integrity

    public var errorDescription: String? {
        switch self {
        case .size: return "Choose a nonempty property list up to 4 MiB."
        case .format: return "The selected file is not a valid Apple property list."
        case .root: return "The property list must have a dictionary root."
        case .integrity: return "The snapshot contents do not match the stored SHA-256 digest."
        }
    }
}

public struct ConfigurationField: Equatable, Identifiable {
    public let path: String
    public let kind: String
    public var id: String { path }
}

public enum Configuration {
    public static let maxBytes = 4 * 1024 * 1024

    public static func inspect(_ data: Data) throws -> [ConfigurationField] {
        guard !data.isEmpty, data.count <= maxBytes else { throw ConfigurationError.size }
        guard let value = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) else {
            throw ConfigurationError.format
        }
        guard let root = value as? [String: Any] else { throw ConfigurationError.root }
        return root.keys.sorted().map { key in
            ConfigurationField(path: key, kind: root[key].map(kind) ?? "Unknown")
        }
    }

    private static func kind(_ value: Any) -> String {
        switch value {
        case is [String: Any]: return "Dictionary"
        case is [Any]: return "Array"
        case is Data: return "Data"
        case is Date: return "Date"
        case is String: return "Text"
        case is NSNumber: return "Number or Boolean"
        default: return "Unknown"
        }
    }
}

public struct Snapshot: Codable, Identifiable {
    public let id: UUID
    public let created: Date
    public let digest: String
    private let original: Data

    public init(original: Data) throws {
        _ = try Configuration.inspect(original)
        self.id = UUID()
        self.created = Date()
        self.digest = Self.hash(original)
        self.original = original
    }

    public func verifiedOriginal() throws -> Data {
        guard original.count <= Configuration.maxBytes else { throw ConfigurationError.size }
        guard Self.hash(original) == digest else { throw ConfigurationError.integrity }
        _ = try Configuration.inspect(original)
        return original
    }

    private static func hash(_ bytes: Data) -> String {
        SHA256.hash(data: bytes).map { String(format: "%02x", Int($0)) }.joined()
    }
}

public struct SnapshotStore {
    private let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    public func save(_ snapshot: Snapshot) throws {
        _ = try snapshot.verifiedOriginal()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var storage = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try storage.setResourceValues(values)
        var options: Data.WritingOptions = [.atomic]
        #if os(iOS)
        options.insert(.completeFileProtection)
        #endif
        try JSONEncoder().encode(snapshot).write(to: url(snapshot.id), options: options)
    }

    public func list() throws -> [UUID] {
        guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .compactMap { UUID(uuidString: $0.deletingPathExtension().lastPathComponent) }
            .sorted { $0.uuidString < $1.uuidString }
    }

    public func load(_ id: UUID) throws -> Snapshot {
        let handle = try FileHandle(forReadingFrom: url(id))
        defer { try? handle.close() }
        let limit = Configuration.maxBytes * 2
        let data = try handle.read(upToCount: limit + 1) ?? Data()
        guard data.count <= limit else { throw ConfigurationError.size }
        let snapshot = try JSONDecoder().decode(Snapshot.self, from: data)
        guard snapshot.id == id else { throw ConfigurationError.integrity }
        _ = try snapshot.verifiedOriginal()
        return snapshot
    }

    public func delete(_ id: UUID) throws {
        try FileManager.default.removeItem(at: url(id))
    }

    private func url(_ id: UUID) -> URL {
        directory.appendingPathComponent(id.uuidString).appendingPathExtension("json")
    }
}
