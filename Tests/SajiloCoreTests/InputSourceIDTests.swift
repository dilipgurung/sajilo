import XCTest

final class InputSourceIDTests: XCTestCase {
    private let bundleID = "com.gurungdilip.inputmethod.Sajilo"
    private let inputSourceID = "com.gurungdilip.inputmethod.Sajilo.Nepali"
    private let warning =
        "Changing the input source ID orphans the input source on existing installs."

    private let bundleResources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("BundleResources")

    func testInfoPlistDeclaresTheShippedIDs() throws {
        let info = try plist("Info.plist")
        XCTAssertEqual(info["CFBundleIdentifier"] as? String, bundleID, warning)

        let modes = try XCTUnwrap(info["ComponentInputModeDict"] as? [String: Any], warning)
        let list = try XCTUnwrap(modes["tsInputModeListKey"] as? [String: Any], warning)
        XCTAssertEqual(Array(list.keys), [inputSourceID], warning)
        let mode = try XCTUnwrap(list[inputSourceID] as? [String: Any], warning)
        XCTAssertEqual(mode["TISInputSourceID"] as? String, inputSourceID, warning)
        XCTAssertEqual(modes["tsVisibleInputModeOrderedArrayKey"] as? [String], [inputSourceID], warning)
    }

    func testLocalizedNamesAreKeyedByTheInputSourceID() throws {
        for path in ["en.lproj/InfoPlist.strings", "ne.lproj/InfoPlist.strings"] {
            XCTAssertNotNil(try plist(path)[inputSourceID], "\(path): \(warning)")
        }
    }

    /// Reads XML property lists and `.strings` files alike.
    private func plist(_ path: String) throws -> [String: Any] {
        let data = try Data(contentsOf: bundleResources.appendingPathComponent(path))
        let object = try PropertyListSerialization.propertyList(from: data, format: nil)
        return try XCTUnwrap(object as? [String: Any], path)
    }
}
