import Foundation

public struct Compatibility: Codable, Equatable, Sendable {
    public enum Support: String, Codable, Sendable {
        case documented = "Apple documents support"
        case unsupported = "Unavailable on this model"
        case unknown = "Unverified model"
        case simulator = "Simulator"
    }

    public let identifier: String
    public let model: String
    public let version: String
    public let build: String
    public let nativeAOD: Support

    public var systemWritesAllowed: Bool { false }

    public init(identifier: String, version: String, build: String, simulator: Bool = false) {
        self.identifier = identifier
        self.version = version
        self.build = build
        let evidence: [String: (String, Support)] = [
            "iPhone15,4": ("iPhone 15", .unsupported),
            "iPhone15,5": ("iPhone 15 Plus", .unsupported),
            "iPhone16,1": ("iPhone 15 Pro", .documented),
            "iPhone16,2": ("iPhone 15 Pro Max", .documented)
        ]
        let entry = evidence[identifier]
        self.model = simulator ? "iOS Simulator" : entry?.0 ?? "Unverified model"
        self.nativeAOD = simulator ? .simulator : entry?.1 ?? .unknown
    }
}
