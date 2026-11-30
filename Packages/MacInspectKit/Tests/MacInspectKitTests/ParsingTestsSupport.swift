import Foundation
import XCTest
@testable import MacInspectKit

/// Loads `probe_*` fixtures copied into the test bundle under `Fixtures/`.
enum ProbeFixture {
    static func data(_ name: String) throws -> Data {
        let url = try XCTUnwrap(
            Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"),
            "Missing fixture \(name).json"
        )
        return try Data(contentsOf: url)
    }

    static func document(_ name: String) throws -> SystemProfilerDocument {
        try XCTUnwrap(SystemProfilerDocument(data: data(name)), "Fixture \(name).json is not a JSON object")
    }

    static func json(_ text: String) -> Data {
        Data(text.utf8)
    }
}
