import Foundation
import XCTest
@testable import AlwaysOnCore

final class CoreTests: XCTestCase {
    func testStandardModelOnRequestedVersion() {
        let item = Compatibility(identifier: "iPhone15,4", version: "27.2.1", build: "fixture")
        XCTAssertEqual(item.model, "iPhone 15")
        XCTAssertEqual(item.nativeAOD, .unsupported)
        XCTAssertFalse(item.systemWritesAllowed)
    }

    func testUnverifiedBuildAndSimulatorFailClosed() {
        let future = Compatibility(identifier: "iPhone99,9", version: "99.0", build: "unknown")
        let simulator = Compatibility(identifier: "iPhone16,1", version: "27.2.1", build: "", simulator: true)
        let pro = Compatibility(identifier: "iPhone16,1", version: "27.2.1", build: "")
        XCTAssertEqual(future.nativeAOD, .unknown)
        XCTAssertEqual(simulator.nativeAOD, .simulator)
        XCTAssertEqual(pro.nativeAOD, .documented)
        for item in [future, simulator, pro] { XCTAssertFalse(item.systemWritesAllowed) }
    }

    func testBinaryAndXML() throws {
        for format in [PropertyListSerialization.PropertyListFormat.binary, .xml] {
            let bytes = try fixture(format)
            let fields = try Configuration.inspect(bytes)
            XCTAssertEqual(fields.map(\.path), ["Example", "Nested"])
            XCTAssertEqual(fields.map(\.kind), ["Text", "Dictionary"])
        }
    }

    func testInvalidConfigurations() throws {
        XCTAssertThrowsError(try Configuration.inspect(Data()))
        XCTAssertThrowsError(try Configuration.inspect(Data("garbage".utf8)))
        XCTAssertThrowsError(try Configuration.inspect(Data(count: Configuration.maxBytes + 1)))
        let array = try PropertyListSerialization.data(fromPropertyList: ["test"], format: .xml, options: 0)
        XCTAssertThrowsError(try Configuration.inspect(array))
    }

    func testSnapshotRoundTripAndTamperDetection() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SnapshotStore(directory: directory)
        let original = try fixture(.binary)
        let snapshot = try Snapshot(original: original)
        try store.save(snapshot)
        XCTAssertEqual(try store.list(), [snapshot.id])
        XCTAssertEqual(try store.load(snapshot.id).verifiedOriginal(), original)

        let file = directory.appendingPathComponent(snapshot.id.uuidString).appendingPathExtension("json")
        var object = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        object["digest"] = String(repeating: "0", count: 64)
        try JSONSerialization.data(withJSONObject: object).write(to: file)
        XCTAssertThrowsError(try store.load(snapshot.id))
        try store.delete(snapshot.id)
        XCTAssertEqual(try store.list(), [])
    }

    private func fixture(_ format: PropertyListSerialization.PropertyListFormat) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: [
            "Example": "Value", "Nested": ["Flag": true]
        ], format: format, options: 0)
    }
}
