import XCTest
import AppKit
@testable import SajiloCore

/// The AGENTS.md "Caps Lock", "Period-to-danda", "Devanagari digits" and
/// "Idle `\` and `*`" sections, driven through `Composer`.
@MainActor
final class IdleKeyTests: XCTestCase {
    // MARK: - Caps Lock: English mode

    func testCapsLockLettersPassThrough() async {
        let h = Harness()
        let handled = await h.press("N", .capsLock)
        XCTAssertFalse(handled)
        XCTAssertEqual(h.field.text, "N")
        XCTAssertEqual(h.field.marked, "")
        XCTAssertEqual(h.composer.state, .idle)
    }

    func testCapsLockLetterCommitsWordInProgressThenInserts() async {
        let h = Harness()
        await h.type("namaste")
        await h.press(Key.down)
        let handled = await h.press("U", .capsLock)
        XCTAssertTrue(handled)
        XCTAssertEqual(h.field.text, "नमस्कारU")
        XCTAssertEqual(h.composer.state, .idle)
    }

    func testCapsLockKeepsIdleDigitsPeriodAndMarksLiteral() async {
        let h = Harness()
        h.field.text = "नमस्ते"
        await h.type("1.\\*", .capsLock)
        XCTAssertEqual(h.field.text, "नमस्ते1.\\*")
    }

    func testCapsLockStillFinishesCompositionWithSpace() async {
        let h = Harness()
        await h.type("namaste")
        await h.press(Key.space, .capsLock)
        XCTAssertEqual(h.field.text, "नमस्ते ")
    }

    func testCapsLockStillFinishesCompositionWithReturnTabAndDigit() async {
        let h = Harness()
        await h.type("namaste")
        await h.press(Key.return, .capsLock)
        await h.type("namaste")
        await h.press(Key.down, .capsLock)
        await h.press(Key.tab, .capsLock)
        await h.type("namaste")
        await h.press("2", .capsLock)
        XCTAssertEqual(h.field.text, "नमस्तेनमस्तेनमस्कार")
    }

    func testCapsLockStillEditsComposition() async {
        let h = Harness()
        await h.type("ramx")
        await h.press(Key.backspace, .capsLock)
        XCTAssertEqual(h.buffer, "ram")
        await h.press(Key.left, .capsLock)
        XCTAssertEqual(h.field.markedCaret, 2)
        await h.press(Key.down, .capsLock)
        XCTAssertEqual(h.selectedIndex, 1)
        await h.press(Key.escape, .capsLock)
        XCTAssertEqual(h.composer.state, .idle)
        XCTAssertEqual(h.field.text, "")
    }

    // MARK: - Period-to-danda

    func testPeriodMidCompositionCommitsThenBecomesDanda() async {
        let h = Harness()
        await h.type("dilip.")
        XCTAssertEqual(h.field.text, "दिलिप।")
    }

    func testPeriodOneSpacePastDevanagariBecomesDanda() async {
        let h = Harness()
        await h.type("namaste .")
        XCTAssertEqual(h.field.text, "नमस्ते ।")
    }

    func testPeriodTwoSpacesPastDevanagariStaysLiteral() async {
        let h = Harness()
        await h.type("namaste  .")
        XCTAssertEqual(h.field.text, "नमस्ते  .")
    }

    func testPeriodAfterExistingDevanagariBecomesDanda() async {
        let h = Harness()
        h.field.text = "नमस्ते"
        await h.press(".")
        XCTAssertEqual(h.field.text, "नमस्ते।")
    }

    func testPeriodAfterLatinStaysLiteral() async {
        let h = Harness()
        await h.type("namaste hi.")
        XCTAssertEqual(h.field.text, "नमस्ते hi.")
    }

    func testSecondPeriodAfterDandaStaysLiteral() async {
        let h = Harness()
        h.field.text = "नमस्ते"
        await h.type("..")
        XCTAssertEqual(h.field.text, "नमस्ते।.")
    }

    func testRetypingPeriodAfterDeletingDandaConvertsAgain() async {
        let h = Harness()
        h.field.text = "नमस्ते"
        await h.press(".")
        await h.press(Key.backspace)
        await h.press(".")
        XCTAssertEqual(h.field.text, "नमस्ते।")
    }

    func testPeriodStaysLiteralWhenClientCannotReadText() async {
        let h = Harness()
        h.field.text = "नमस्ते"
        h.field.readable = false
        await h.press(".")
        XCTAssertEqual(h.field.text, "नमस्ते.")
    }

    // MARK: - Devanagari digits

    func testIdleDigitsBecomeDevanagari() async {
        let h = Harness()
        await h.type("123")
        XCTAssertEqual(h.field.text, "१२३")
    }

    func testDigitsAfterCommittedWord() async {
        let h = Harness()
        await h.type("namaste")
        await h.press(Key.tab)
        await h.type("123")
        XCTAssertEqual(h.field.text, "नमस्ते१२३")
    }

    func testDigitsAroundLatinWord() async {
        let h = Harness()
        await h.type("123abc 456")
        XCTAssertEqual(h.field.text, "१२३abc ४५६")
    }

    func testDigitOneMidCompositionSelectsFirstCandidate() async {
        let h = Harness()
        await h.type("namaste1")
        XCTAssertEqual(h.field.text, "नमस्ते")
    }

    func testZeroMidCompositionCommitsThenBecomesDevanagari() async {
        let h = Harness()
        await h.type("namaste0")
        XCTAssertEqual(h.field.text, "नमस्ते०")
    }

    func testDecimalPointAfterIdleDigitStaysLiteral() async {
        let h = Harness()
        await h.type("3.14")
        XCTAssertEqual(h.field.text, "३.१४")
    }

    func testPeriodAfterNewlineStaysLiteral() async {
        let h = Harness()
        h.field.text = "नमस्ते\n"
        await h.press(".")
        XCTAssertEqual(h.field.text, "नमस्ते\n.")
    }

    func testPeriodAfterTabFollowingDevanagariStaysLiteral() async {
        let h = Harness()
        h.field.text = "नमस्ते\t"
        await h.press(".")
        XCTAssertEqual(h.field.text, "नमस्ते\t.")
    }

    func testPeriodAfterSpacedDandaOrDigitStaysLiteral() async {
        let h = Harness()
        h.field.text = "नमस्ते। "
        await h.press(".")
        XCTAssertEqual(h.field.text, "नमस्ते। .")
        h.field.text = "५ "
        await h.press(".")
        XCTAssertEqual(h.field.text, "५ .")
        h.field.text = "नमस्ते॥"
        await h.press(".")
        XCTAssertEqual(h.field.text, "नमस्ते॥.")
    }

    // MARK: - Idle `\` and `*`

    func testIdleBackslashAddsHalantAfterDevanagari() async {
        let h = Harness()
        h.field.text = "नमस्ते"
        let handled = await h.press("\\")
        XCTAssertTrue(handled)
        XCTAssertEqual(h.field.text, "नमस्ते्")
    }

    func testIdleAsteriskAddsAnusvaraAfterDevanagari() async {
        let h = Harness()
        h.field.text = "राम"
        await h.press("*")
        XCTAssertEqual(h.field.text, "रामं")
    }

    func testIdleMarksStayLiteralAfterSpaceOrLatin() async {
        let h = Harness()
        h.field.text = "राम "
        await h.press("*")
        XCTAssertEqual(h.field.text, "राम *")
        h.field.text = "abc"
        await h.press("\\")
        XCTAssertEqual(h.field.text, "abc\\")
        h.field.text = ""
        await h.press("*")
        XCTAssertEqual(h.field.text, "*")
    }

    func testIdleMarksStayLiteralAfterDigitOrDanda() async {
        let h = Harness()
        await h.type("5*3")
        XCTAssertEqual(h.field.text, "५*३")
        h.field.text = "नमस्ते।"
        await h.press("\\")
        XCTAssertEqual(h.field.text, "नमस्ते।\\")
        h.field.text = "नमस्ते॥"
        await h.press("*")
        XCTAssertEqual(h.field.text, "नमस्ते॥*")
    }

    // MARK: - Command and Control chords

    func testCommandAndControlChordsPassThroughUntouchedWhenIdle() async {
        let h = Harness()
        for key in ["1", "0", ".", "\\", "*"] {
            for modifier: NSEvent.ModifierFlags in [.command, .control] {
                h.field.text = "नमस्ते"
                let handled = await h.press(key, modifier)
                XCTAssertFalse(handled, "\(key) with \(modifier)")
                XCTAssertEqual(h.field.text, "नमस्ते", "\(key) with \(modifier)")
            }
        }
    }

    func testCommandChordPassesThroughWithCapsLockToo() async {
        let h = Harness()
        let handled = await h.press("1", [.command, .capsLock])
        XCTAssertFalse(handled)
        XCTAssertEqual(h.field.text, "")
    }
}
