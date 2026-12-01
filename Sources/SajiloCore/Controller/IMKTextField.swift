import Foundation
import AppKit
@preconcurrency import InputMethodKit

/// `HostTextField` over the client proxy IMK hands each call. Every method
/// is a no-op when the client doesn't speak `IMKTextInput`.
///
/// Unchecked Sendable: IMK delivers the proxy on the main thread and the
/// controller only crosses into `MainActor.assumeIsolated` with it, so it
/// never actually leaves the main thread. The compiler can't see that
/// because the IMK overrides are nonisolated.
struct IMKTextField: @unchecked Sendable {
    private let client: IMKTextInput?

    init(_ sender: Any?) {
        client = sender as? IMKTextInput
    }
}

extension IMKTextField: HostTextField {
    private static let noReplacement = NSRange(location: NSNotFound, length: 0)

    func insertText(_ text: String) {
        client?.insertText(text, replacementRange: Self.noReplacement)
    }

    func setMarkedText(_ text: String, caretOffset: Int) {
        let attributed = NSAttributedString(
            string: text,
            attributes: [
                .underlineStyle: NSUnderlineStyle.single.rawValue,
                .underlineColor: NSColor.labelColor,
                .foregroundColor: NSColor.labelColor,
            ]
        )
        client?.setMarkedText(
            attributed,
            selectionRange: NSRange(location: caretOffset, length: 0),
            replacementRange: Self.noReplacement
        )
    }

    func clearMarkedText() {
        client?.setMarkedText(
            "",
            selectionRange: NSRange(location: 0, length: 0),
            replacementRange: Self.noReplacement
        )
    }

    func textBeforeCaret(utf16Length: Int) -> String? {
        guard let client else { return nil }
        let sel = client.selectedRange()
        guard sel.location != NSNotFound, sel.location > 0 else { return nil }
        let start = max(0, sel.location - utf16Length)
        var actual = NSRange(location: 0, length: 0)
        return client.string(
            from: NSRange(location: start, length: sel.location - start),
            actualRange: &actual
        )
    }

    func caretRect() -> NSRect {
        var lineRect = NSRect.zero
        _ = client?.attributes(forCharacterIndex: 0, lineHeightRectangle: &lineRect)
        return lineRect
    }
}
