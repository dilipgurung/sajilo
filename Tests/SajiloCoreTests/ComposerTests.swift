import XCTest
import AppKit
@testable import SajiloCore

/// Drives `Composer` through the AGENTS.md "Composition keys" table.
@MainActor
final class ComposerTests: XCTestCase {
    func testLettersComposeAndShowCandidates() async {
        let h = Harness()
        await h.type("namaste")
        XCTAssertEqual(h.field.marked, "namaste")
        XCTAssertEqual(h.field.markedCaret, 7)
        XCTAssertEqual(h.field.text, "")
        XCTAssertEqual(h.candidates, ["नमस्ते", "नमस्कार"])
        XCTAssertEqual(h.panel.shown, ["नमस्ते", "नमस्कार"])
        XCTAssertTrue(h.panel.isVisible)
        XCTAssertEqual(h.panel.caret, h.field.rect)
    }

    func testLetterInsertsAtCaret() async {
        let h = Harness()
        await h.type("namste")
        for _ in 0..<3 { await h.press(Key.left) }
        await h.press("a")
        XCTAssertEqual(h.buffer, "namaste")
        XCTAssertEqual(h.field.markedCaret, 4)
        XCTAssertEqual(h.candidates, ["नमस्ते", "नमस्कार"])
    }

    func testNoCandidatesHidesPanel() async {
        let h = Harness()
        await h.type("ram")
        await h.press("x")
        XCTAssertEqual(h.candidates, [])
        XCTAssertFalse(h.panel.isVisible)
    }

    func testBackspaceDeletesBeforeCaret() async {
        let h = Harness()
        await h.type("ramx")
        let handled = await h.press(Key.backspace)
        XCTAssertTrue(handled)
        XCTAssertEqual(h.field.marked, "ram")
        XCTAssertEqual(h.candidates, ["राम", "रम", "रामको"])
    }

    func testBackspaceEmptyingBufferEndsComposition() async {
        let h = Harness()
        await h.type("ra")
        await h.press(Key.backspace)
        await h.press(Key.backspace)
        XCTAssertEqual(h.composer.state, .idle)
        XCTAssertEqual(h.field.marked, "")
        XCTAssertFalse(h.panel.isVisible)
        let handled = await h.press(Key.backspace)
        XCTAssertFalse(handled, "idle Backspace belongs to the app")
    }

    func testBackspaceAtStartOfBufferIsNoOp() async {
        let h = Harness()
        await h.type("ram")
        for _ in 0..<3 { await h.press(Key.left) }
        let handled = await h.press(Key.backspace)
        XCTAssertTrue(handled)
        XCTAssertEqual(h.buffer, "ram")
        XCTAssertEqual(h.field.markedCaret, 0)
        XCTAssertEqual(h.field.text, "")
    }

    func testSpaceCommitsHighlightedThenInsertsSpace() async {
        let h = Harness()
        await h.type("namaste")
        await h.press(Key.down)
        let handled = await h.press(Key.space)
        XCTAssertFalse(handled, "the app inserts the space")
        XCTAssertEqual(h.field.text, "नमस्कार ")
        XCTAssertEqual(h.composer.state, .idle)
        XCTAssertFalse(h.panel.isVisible)
    }

    func testReturnCommitsHighlightedWithoutNewline() async {
        let h = Harness()
        await h.type("namaste")
        let handled = await h.press(Key.return)
        XCTAssertTrue(handled)
        XCTAssertEqual(h.field.text, "नमस्ते")
    }

    func testShiftReturnCommitsRawRoman() async {
        let h = Harness()
        await h.type("namaste")
        let handled = await h.press(Key.return, .shift)
        XCTAssertTrue(handled)
        XCTAssertEqual(h.field.text, "namaste")
        XCTAssertEqual(h.composer.state, .idle)
    }

    func testEscapeCancels() async {
        let h = Harness()
        await h.type("namaste")
        let handled = await h.press(Key.escape)
        XCTAssertTrue(handled)
        XCTAssertEqual(h.field.text, "")
        XCTAssertEqual(h.field.marked, "")
        XCTAssertEqual(h.composer.state, .idle)
        XCTAssertFalse(h.panel.isVisible)
    }

    func testTabCommitsFirstCandidateEvenWhenAnotherIsHighlighted() async {
        let h = Harness()
        await h.type("namaste")
        await h.press(Key.down)
        let handled = await h.press(Key.tab)
        XCTAssertTrue(handled)
        XCTAssertEqual(h.field.text, "नमस्ते")
    }

    func testDigitCommitsCandidateAtThatIndex() async {
        let h = Harness()
        await h.type("ram")
        let handled = await h.press("3")
        XCTAssertTrue(handled)
        XCTAssertEqual(h.field.text, "रामको")
        XCTAssertEqual(h.composer.state, .idle)
    }

    func testDigitBeyondCandidatesIsSwallowedAndChangesNothing() async {
        let h = Harness()
        await h.type("dilip")
        await h.press(Key.down)
        let handled = await h.press("3")
        XCTAssertTrue(handled)
        XCTAssertEqual(h.field.text, "")
        XCTAssertEqual(h.field.marked, "dilip")
        XCTAssertEqual(h.buffer, "dilip")
        XCTAssertEqual(h.candidates, ["दिलिप", "दिलीप"])
        XCTAssertEqual(h.selectedIndex, 1)
        XCTAssertEqual(h.panel.selectedIndex, 1)
        XCTAssertTrue(h.panel.isVisible)
    }

    func testDigitWithNoCandidatesIsSwallowed() async {
        let h = Harness()
        await h.type("xyz")
        let handled = await h.press("1")
        XCTAssertTrue(handled)
        XCTAssertEqual(h.field.text, "")
        XCTAssertEqual(h.buffer, "xyz")
    }

    func testTabWithNoCandidatesCommitsRaw() async {
        let h = Harness()
        await h.type("xyz")
        let handled = await h.press(Key.tab)
        XCTAssertTrue(handled)
        XCTAssertEqual(h.field.text, "xyz")
        XCTAssertEqual(h.composer.state, .idle)
    }

    func testPunctuationCommitsHighlightedThenInserts() async {
        let h = Harness()
        await h.type("namaste")
        await h.press(Key.down)
        let handled = await h.press(",")
        XCTAssertTrue(handled)
        XCTAssertEqual(h.field.text, "नमस्कार,")
    }

    func testArrowsMoveSelectionWithinCandidates() async {
        let h = Harness()
        await h.type("ram")
        for _ in 0..<5 { await h.press(Key.down) }
        XCTAssertEqual(h.selectedIndex, 2)
        XCTAssertEqual(h.panel.selectedIndex, 2)
        await h.press(Key.up)
        XCTAssertEqual(h.selectedIndex, 1)
        for _ in 0..<5 { await h.press(Key.up) }
        XCTAssertEqual(h.selectedIndex, 0)
        XCTAssertEqual(h.panel.selectedIndex, 0)
    }

    func testArrowsWithoutCandidatesAreSwallowed() async {
        let h = Harness()
        await h.type("xyz")
        let handled = await h.press(Key.down)
        XCTAssertTrue(handled)
        XCTAssertEqual(h.selectedIndex, 0)
        XCTAssertEqual(h.buffer, "xyz")
    }

    func testLeftRightMoveCaretClampedAndNeverCommit() async {
        let h = Harness()
        await h.type("ram")
        await h.press(Key.down)
        let handled = await h.press(Key.left)
        XCTAssertTrue(handled)
        XCTAssertEqual(h.field.markedCaret, 2)
        XCTAssertEqual(h.field.marked, "ram")
        XCTAssertEqual(h.selectedIndex, 1, "the candidates stay valid")
        for _ in 0..<5 { await h.press(Key.left) }
        XCTAssertEqual(h.field.markedCaret, 0)
        for _ in 0..<5 { await h.press(Key.right) }
        XCTAssertEqual(h.field.markedCaret, 3)
        XCTAssertEqual(h.field.text, "")
    }

    func testCommandAndControlChordsPassThroughWhileComposing() async {
        let h = Harness()
        await h.type("ram")
        let cmd = await h.press("s", .command)
        let ctrl = await h.press("a", .control)
        XCTAssertFalse(cmd)
        XCTAssertFalse(ctrl)
        XCTAssertEqual(h.buffer, "ram")
        XCTAssertEqual(h.field.marked, "ram")
        XCTAssertEqual(h.field.text, "")
    }

    func testCommandChordPassesThroughWhenIdle() async {
        let h = Harness()
        let handled = await h.press("a", .command)
        XCTAssertFalse(handled)
        XCTAssertEqual(h.composer.state, .idle)
    }

    func testCommittingACandidateTeachesTheLearner() async {
        let h = Harness()
        await h.type("namaste")
        await h.press("2")
        let selections = await h.engine.selections(count: 1)
        XCTAssertEqual(selections, [Selection(input: "namaste", output: "नमस्कार")])
    }

    func testCommitCommitsHighlightedCandidate() async {
        let h = Harness()
        await h.type("namaste")
        await h.press(Key.down)
        h.composer.commit(in: h.field)
        XCTAssertEqual(h.field.text, "नमस्कार")
        XCTAssertEqual(h.composer.state, .idle)
    }

    func testCommitWithoutCandidatesCommitsRaw() async {
        let h = Harness()
        await h.type("xyz")
        h.composer.commit(in: h.field)
        XCTAssertEqual(h.field.text, "xyz")
    }

    func testCancelClearsMarkedText() async {
        let h = Harness()
        await h.type("namaste")
        h.composer.cancel(in: h.field)
        XCTAssertEqual(h.field.marked, "")
        XCTAssertEqual(h.field.text, "")
        XCTAssertEqual(h.composer.state, .idle)
        XCTAssertFalse(h.panel.isVisible)
    }

    func testStaleLookupResultIsIgnored() async {
        let engine = FakeEngine(["ra": ["र"], "ram": ["राम"]], holding: true)
        let h = Harness(engine)
        h.sendEach("ra")
        let stale = h.composer.pendingLookup
        h.send("m")
        await engine.release("ram")
        await h.composer.pendingLookup?.value
        await engine.release("ra")
        await stale?.value
        XCTAssertEqual(h.candidates, ["राम"])
        XCTAssertEqual(h.panel.shown, ["राम"])
        await engine.releaseAll()
    }

    // MARK: - Commit while the lookup is pending

    /// Types `keys` and presses `final` before the asynchronous lookup
    /// returns, then lets it return.
    private func commitBeforeLookup(
        _ keys: String,
        then final: String,
        _ modifierFlags: NSEvent.ModifierFlags = []
    ) async -> Harness {
        let h = Harness(FakeEngine(Harness.words, holding: true))
        h.sendEach(keys)
        h.send(final, modifierFlags)
        await h.engine.releaseAll()
        await h.composer.pendingLookup?.value
        return h
    }

    func testSpaceBeforeLookupReturnsCommitsTheCandidate() async {
        let h = await commitBeforeLookup("namaste", then: Key.space)
        XCTAssertEqual(h.field.text, "नमस्ते ")
        XCTAssertEqual(h.composer.state, .idle)
        XCTAssertFalse(h.panel.isVisible)
    }

    func testReturnBeforeLookupReturnsCommitsTheCandidate() async {
        let h = await commitBeforeLookup("namaste", then: Key.return)
        XCTAssertEqual(h.field.text, "नमस्ते")
    }

    func testTabBeforeLookupReturnsCommitsTheCandidate() async {
        let h = await commitBeforeLookup("namaste", then: Key.tab)
        XCTAssertEqual(h.field.text, "नमस्ते")
    }

    func testDigitBeforeLookupReturnsCommitsThatCandidate() async {
        let one = await commitBeforeLookup("namaste", then: "1")
        XCTAssertEqual(one.field.text, "नमस्ते")
        let two = await commitBeforeLookup("namaste", then: "2")
        XCTAssertEqual(two.field.text, "नमस्कार")
    }

    func testPunctuationBeforeLookupReturnsCommitsTheCandidate() async {
        let h = await commitBeforeLookup("namaste", then: ",")
        XCTAssertEqual(h.field.text, "नमस्ते,")
    }

    func testCapsLockLetterBeforeLookupReturnsCommitsTheCandidate() async {
        let h = await commitBeforeLookup("namaste", then: "U", .capsLock)
        XCTAssertEqual(h.field.text, "नमस्तेU")
    }

    func testCommitBeforeLookupReturnsCommitsTheCandidate() async {
        let h = Harness(FakeEngine(Harness.words, holding: true))
        h.sendEach("namaste")
        h.composer.commit(in: h.field)
        await h.engine.releaseAll()
        await h.composer.pendingLookup?.value
        XCTAssertEqual(h.field.text, "नमस्ते")
        XCTAssertEqual(h.composer.state, .idle)
    }

    func testSpaceBeforeLookupWithNoCandidatesCommitsRaw() async {
        let h = await commitBeforeLookup("xyz", then: Key.space)
        XCTAssertEqual(h.field.text, "xyz ")
    }

    func testOutOfRangeDigitBeforeLookupReturnsShowsTheCandidates() async {
        let h = await commitBeforeLookup("dilip", then: "3")
        XCTAssertEqual(h.field.text, "")
        XCTAssertEqual(h.buffer, "dilip")
        XCTAssertEqual(h.candidates, ["दिलिप", "दिलीप"])
        XCTAssertEqual(h.panel.shown, ["दिलिप", "दिलीप"])
        XCTAssertTrue(h.panel.isVisible)
    }

    // MARK: - Current behaviour that differs from the spec

    func testBufferStopsAcceptingLettersAt64() async {
        let h = Harness()
        let full = String(repeating: "a", count: 64)
        await h.type(full)
        let lookup = h.composer.pendingLookup
        let handled = h.send("b")
        XCTAssertTrue(handled)
        h.send("\\")
        await h.press(Key.left)
        h.send("c")
        XCTAssertEqual(h.buffer, full)
        XCTAssertEqual(h.field.marked, full)
        XCTAssertEqual(h.field.markedCaret, 63)
        XCTAssertEqual(h.field.text, "")
        XCTAssertTrue(h.composer.pendingLookup == lookup, "no new lookup")
    }

    // MARK: - Keys the router doesn't classify

    func testUnclassifiedKeyCommitsHighlightedThenPassesThrough() async {
        let keys = [
            "\u{F728}", // Forward Delete
            "\u{F729}", // Home
            "\u{F72B}", // End
            "\u{F72C}", // Page Up
            "\u{F72D}", // Page Down
            "\u{F704}", // F1
        ]
        for key in keys {
            let h = Harness()
            await h.type("ram")
            await h.press(Key.down)
            let handled = await h.press(key)
            XCTAssertFalse(handled, "U+\(String(key.unicodeScalars.first!.value, radix: 16))")
            XCTAssertEqual(h.field.text, "रम")
            XCTAssertEqual(h.field.marked, "")
            XCTAssertEqual(h.composer.state, .idle)
            XCTAssertFalse(h.panel.isVisible)
        }
    }

    func testOptionLetterCommitsThenReachesTheApp() async {
        let h = Harness()
        await h.type("ram")
        let handled = await h.press("å", .option)
        XCTAssertFalse(handled)
        XCTAssertEqual(h.field.text, "रामå")
        XCTAssertEqual(h.composer.state, .idle)
    }

    func testDeadKeyCommitsThenReachesTheApp() async {
        let h = Harness()
        await h.type("ram")
        let handled = await h.press("", .option)
        XCTAssertFalse(handled)
        XCTAssertEqual(h.field.text, "राम")
        XCTAssertEqual(h.composer.state, .idle)
    }

    func testUnclassifiedKeyWithNoCandidatesCommitsRaw() async {
        let h = Harness()
        await h.type("xyz")
        await h.press("\u{F728}")
        XCTAssertEqual(h.field.text, "xyz")
        XCTAssertEqual(h.composer.state, .idle)
    }

    func testCommandFunctionKeyStillPassesThroughWhileComposing() async {
        let h = Harness()
        await h.type("ram")
        let handled = await h.press("\u{F72B}", .command)
        XCTAssertFalse(handled)
        XCTAssertEqual(h.buffer, "ram")
        XCTAssertEqual(h.field.marked, "ram")
    }
}
