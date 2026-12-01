import XCTest
@testable import SajiloCore

/// Which commits teach the learner. A commit that records nothing is
/// followed by one that does, so the engine's list shows both outcomes.
@MainActor
final class LearningControlTests: XCTestCase {
    private func makeDefaults() -> UserDefaults {
        let name = "SajiloTests.\(UUID())"
        addTeardownBlock { UserDefaults().removePersistentDomain(forName: name) }
        return UserDefaults(suiteName: name)!
    }

    func testPausedSpaceRecordsNothingAndResumedRecordsExactly() async {
        let settings = LearningSettings(defaults: makeDefaults())
        let h = Harness(learning: Harness.learning(settings: settings))
        settings.isPaused = true
        await h.type("namaste")
        await h.press(Key.space)
        XCTAssertEqual(h.field.text, "नमस्ते ")

        settings.isPaused = false
        await h.type("dilip")
        await h.press(Key.space)
        let recorded = await h.engine.selections(count: 1)
        XCTAssertEqual(recorded, [Selection(input: "dilip", output: "दिलिप", source: .system)])
    }

    func testSecureInputRecordsNothing() async {
        var secure = true
        let h = Harness(learning: Harness.learning(secureInput: { secure }))
        await h.type("namaste")
        await h.press(Key.space)
        XCTAssertEqual(h.field.text, "नमस्ते ")

        secure = false
        await h.type("dilip")
        await h.press(Key.return)
        let recorded = await h.engine.selections(count: 1)
        XCTAssertEqual(recorded, [Selection(input: "dilip", output: "दिलिप")])
    }

    func testImplicitCommitInsertsButRecordsNothing() async {
        let h = Harness()
        await h.type("namaste")
        await h.press(Key.down)
        h.composer.commit(in: h.field)
        XCTAssertEqual(h.field.text, "नमस्कार")
        XCTAssertEqual(h.composer.state, .idle)

        // The same word, with the other candidate, so a recorded implicit
        // commit can't pass for this one.
        await h.type("namaste")
        await h.press(Key.space)
        let recorded = await h.engine.selections(count: 1)
        XCTAssertEqual(recorded, [Selection(input: "namaste", output: "नमस्ते")])
    }

    func testPauseSettingRoundTripsThroughDefaults() {
        let defaults = makeDefaults()
        XCTAssertFalse(LearningSettings(defaults: defaults).isPaused)
        LearningSettings(defaults: defaults).isPaused = true
        XCTAssertTrue(LearningSettings(defaults: defaults).isPaused)
        XCTAssertEqual(defaults.object(forKey: "learningPaused") as? Bool, true)
        LearningSettings(defaults: defaults).isPaused = false
        XCTAssertFalse(LearningSettings(defaults: defaults).isPaused)
    }
}
