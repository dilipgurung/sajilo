import XCTest
import AppKit
@testable import SajiloCore

/// The behaviour.md "Dot key and danda" section, driven through `Composer`.
@MainActor
final class DotRunTests: XCTestCase {
    private func isDotRun(_ h: Harness) -> Bool {
        if case .dotRun = h.composer.state { return true }
        return false
    }

    /// Presses `.` `presses` times after `before`, returning the marked text
    /// and what Space commits.
    private func run(after before: String, presses: Int) async -> (marked: String, text: String) {
        let h = Harness()
        h.field.text = before
        await h.type(String(repeating: ".", count: presses))
        let marked = h.field.marked
        await h.press(Key.space)
        return (marked, h.field.text)
    }

    // MARK: - The table

    func testWordContext() async {
        let expected = [1: "।", 2: "।।", 3: "...", 4: "...."]
        for (presses, dots) in expected {
            let result = await run(after: "नमस्ते", presses: presses)
            XCTAssertEqual(result.marked, dots, "\(presses) presses")
            XCTAssertEqual(result.text, "नमस्ते\(dots) ", "\(presses) presses")
        }
    }

    func testNumberContext() async {
        let expected = [1: ".", 2: "।", 3: "...", 4: "...."]
        for before in ["५", "5"] {
            for (presses, dots) in expected {
                let result = await run(after: before, presses: presses)
                XCTAssertEqual(result.marked, dots, "\(presses) presses after \(before)")
                XCTAssertEqual(result.text, "\(before)\(dots) ", "\(presses) presses after \(before)")
            }
        }
    }

    func testSpaceLatinAndDandaGiveWordContext() async {
        for before in ["नमस्ते ", "५ ", "hi", "नमस्ते।", "नमस्ते\n"] {
            let result = await run(after: before, presses: 1)
            XCTAssertEqual(result.text, "\(before)। ", before)
        }
    }

    func testRunIsMarkedTextWithoutCandidates() async {
        let h = Harness()
        h.field.text = "नमस्ते"
        let handled = await h.press(".")
        XCTAssertTrue(handled)
        XCTAssertTrue(isDotRun(h))
        XCTAssertEqual(h.field.marked, "।")
        XCTAssertEqual(h.field.markedCaret, 1)
        XCTAssertEqual(h.field.text, "नमस्ते")
        XCTAssertFalse(h.panel.isVisible)
    }

    // MARK: - Examples

    func testExamples() async {
        let cases = [
            "namaste.": "नमस्ते।",
            "3.14": "३.१४",
            "500..": "५००।",
            "...": "...",
            "|.": "।।",
            "namaste. ram.": "नमस्ते। राम।",
        ]
        for (keys, expected) in cases {
            let h = Harness()
            await h.type(keys)
            h.composer.commit(in: h.field)
            XCTAssertEqual(h.field.text, expected, keys)
        }
    }

    // MARK: - Where the context comes from

    func testContextFromMemoryBeatsTheDocument() async {
        let h = Harness()
        await h.press("5")
        // A client that reports its text late still shows the old text.
        h.field.text = "नमस्ते"
        await h.press(".")
        XCTAssertEqual(h.field.marked, ".")
    }

    func testContextFromMemoryWhenTheDocumentIsUnreadable() async {
        let h = Harness()
        h.field.readable = false
        await h.type("5.")
        XCTAssertEqual(h.field.marked, ".")
    }

    func testContextFromTheDocumentWithoutMemory() async {
        let h = Harness()
        h.field.text = "३"
        await h.press(".")
        XCTAssertEqual(h.field.marked, ".")
    }

    func testUnknownContextIsWord() async {
        let empty = Harness()
        await empty.press(".")
        XCTAssertEqual(empty.field.marked, "।")

        let unreadable = Harness()
        unreadable.field.text = "५"
        unreadable.field.readable = false
        await unreadable.press(".")
        XCTAssertEqual(unreadable.field.marked, "।")
    }

    func testKeyTheAppHandlesForgetsMemory() async {
        let h = Harness()
        h.field.readable = false
        await h.press("5")
        await h.press(Key.left)
        await h.press(".")
        XCTAssertEqual(h.field.marked, "।")
    }

    func testImplicitCommitAndCancelForgetMemory() async {
        let committed = Harness()
        committed.field.readable = false
        await committed.press("5")
        committed.composer.commit(in: committed.field)
        await committed.press(".")
        XCTAssertEqual(committed.field.marked, "।")

        let cancelled = Harness()
        cancelled.field.readable = false
        await cancelled.press("5")
        cancelled.composer.cancel(in: cancelled.field)
        await cancelled.press(".")
        XCTAssertEqual(cancelled.field.marked, "।")
    }

    // MARK: - Mid-composition

    func testPeriodMidCompositionCommitsHighlightedThenStartsRun() async {
        let h = Harness()
        await h.type("namaste")
        await h.press(Key.down)
        let handled = await h.press(".")
        XCTAssertTrue(handled)
        XCTAssertEqual(h.field.text, "नमस्कार")
        XCTAssertEqual(h.field.marked, "।")
        XCTAssertFalse(h.panel.isVisible)
        await h.press(".")
        XCTAssertEqual(h.field.marked, "।।")
    }

    func testPeriodMidCompositionTakesContextFromTheCommittedText() async {
        let h = Harness()
        h.field.readable = false
        await h.type("xyz.")
        XCTAssertEqual(h.field.marked, "।")
    }

    func testPeriodMidCompositionRecordsTheWordButNotTheRun() async {
        let h = Harness()
        await h.type("dilip..")
        await h.press(Key.space)
        XCTAssertEqual(h.field.text, "दिलिप।। ")
        let selections = await h.engine.selections(count: 1)
        for _ in 0..<10 { await Task.yield() }
        XCTAssertEqual(selections, [Selection(input: "dilip", output: "दिलिप")])
        let after = await h.engine.selections
        XCTAssertEqual(after.count, 1)
    }

    func testRunAloneRecordsNothing() async {
        let h = Harness()
        await h.type("..")
        await h.press(Key.space)
        h.field.text = "५"
        await h.type(".")
        h.composer.commit(in: h.field)
        for _ in 0..<10 { await Task.yield() }
        let selections = await h.engine.selections
        XCTAssertEqual(selections, [])
    }

    // MARK: - Editing the run

    func testBackspaceShortensTheRun() async {
        let h = Harness()
        h.field.text = "नमस्ते"
        await h.type("...")
        await h.press(Key.backspace)
        XCTAssertEqual(h.field.marked, "।।")
        await h.press(Key.backspace)
        XCTAssertEqual(h.field.marked, "।")
        await h.press(Key.backspace)
        XCTAssertEqual(h.field.marked, "")
        XCTAssertEqual(h.composer.state, .idle)
        XCTAssertEqual(h.field.text, "नमस्ते")
        let handled = await h.press(Key.backspace)
        XCTAssertFalse(handled, "an idle Backspace reaches the app")
    }

    func testEscapeDiscardsTheRun() async {
        let h = Harness()
        h.field.text = "नमस्ते"
        await h.type("..")
        let handled = await h.press(Key.escape)
        XCTAssertTrue(handled)
        XCTAssertEqual(h.field.marked, "")
        XCTAssertEqual(h.field.text, "नमस्ते")
        XCTAssertEqual(h.composer.state, .idle)
    }

    func testRunStopsGrowingAt64Presses() async {
        let h = Harness()
        await h.type(String(repeating: ".", count: 70))
        XCTAssertEqual(h.field.marked, String(repeating: ".", count: 64))
    }

    // MARK: - Resolving the run

    func testSpaceCommitsTheRunThenInsertsASpace() async {
        let h = Harness()
        h.field.text = "नमस्ते"
        await h.press(".")
        let handled = await h.press(Key.space)
        XCTAssertFalse(handled)
        XCTAssertEqual(h.field.text, "नमस्ते। ")
        XCTAssertEqual(h.composer.state, .idle)
    }

    func testReturnCommitsTheRunThenReachesTheApp() async {
        let h = Harness()
        h.field.text = "नमस्ते"
        await h.press(".")
        let handled = await h.press(Key.return)
        XCTAssertFalse(handled, "the app inserts the newline")
        XCTAssertEqual(h.field.text, "नमस्ते।")
        XCTAssertEqual(h.composer.state, .idle)
    }

    func testLetterCommitsTheRunThenStartsAWord() async {
        let h = Harness()
        h.field.text = "नमस्ते"
        await h.type(".ram")
        XCTAssertEqual(h.field.text, "नमस्ते।")
        XCTAssertEqual(h.buffer, "ram")
        XCTAssertEqual(h.field.marked, "ram")
        XCTAssertTrue(h.panel.isVisible)
    }

    func testDigitCommitsTheRunThenBecomesDevanagari() async {
        let h = Harness()
        await h.type("3.1")
        XCTAssertEqual(h.field.text, "३.१")
        XCTAssertEqual(h.composer.state, .idle)
    }

    func testPipeCommitsTheRunThenInsertsADanda() async {
        let h = Harness()
        h.field.text = "नमस्ते"
        await h.type(".|")
        XCTAssertEqual(h.field.text, "नमस्ते।।")
        XCTAssertEqual(h.composer.state, .idle)
    }

    func testOtherKeyCommitsTheRunThenReachesTheApp() async {
        let h = Harness()
        await h.type("5.")
        let handled = await h.press("\u{F728}")
        XCTAssertFalse(handled)
        XCTAssertEqual(h.field.text, "५.")
        XCTAssertEqual(h.composer.state, .idle)
    }

    func testShortcutLeavesTheRunInPlace() async {
        let h = Harness()
        h.field.text = "नमस्ते"
        await h.press(".")
        let handled = await h.press("s", .command)
        XCTAssertFalse(handled)
        XCTAssertEqual(h.field.marked, "।")
        XCTAssertTrue(isDotRun(h))
    }

    func testImplicitCommitCommitsTheRun() async {
        let h = Harness()
        h.field.text = "नमस्ते"
        await h.type("..")
        h.composer.commit(in: h.field)
        XCTAssertEqual(h.field.text, "नमस्ते।।")
        XCTAssertEqual(h.composer.state, .idle)
    }

    func testCancelDiscardsTheRun() async {
        let h = Harness()
        await h.press(".")
        h.composer.cancel(in: h.field)
        XCTAssertEqual(h.field.marked, "")
        XCTAssertEqual(h.field.text, "")
        XCTAssertEqual(h.composer.state, .idle)
    }

    // MARK: - `|`

    func testPipeInIdleTypesADanda() async {
        let h = Harness()
        h.field.text = "नमस्ते"
        let handled = await h.press("|")
        XCTAssertTrue(handled)
        XCTAssertEqual(h.field.text, "नमस्ते।")
    }

    func testPipeMidCompositionCommitsHighlightedThenTypesADanda() async {
        let h = Harness()
        await h.type("namaste")
        await h.press(Key.down)
        await h.press("|")
        XCTAssertEqual(h.field.text, "नमस्कार।")
        XCTAssertEqual(h.composer.state, .idle)
    }

    // MARK: - Caps Lock

    func testCapsLockPeriodIsLiteralWithoutARun() async {
        let h = Harness()
        h.field.text = "नमस्ते"
        let handled = await h.press(".", .capsLock)
        XCTAssertFalse(handled)
        XCTAssertEqual(h.field.text, "नमस्ते.")
        XCTAssertEqual(h.composer.state, .idle)
    }

    func testCapsLockPeriodMidCompositionCommitsThenStaysLiteral() async {
        let h = Harness()
        await h.type("namaste")
        await h.type(".|", .capsLock)
        XCTAssertEqual(h.field.text, "नमस्ते.|")
        XCTAssertEqual(h.composer.state, .idle)
    }

    func testCapsLockPeriodCommitsALiveRunThenStaysLiteral() async {
        let h = Harness()
        h.field.text = "नमस्ते"
        await h.press(".")
        await h.press(".", .capsLock)
        XCTAssertEqual(h.field.text, "नमस्ते।.")
        XCTAssertEqual(h.composer.state, .idle)
    }
}
