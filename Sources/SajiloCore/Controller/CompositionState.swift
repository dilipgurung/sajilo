import Foundation

/// The Roman text being composed plus the caret position within it,
/// measured in `Character`s from the start. Left/Right move the caret so
/// the user can fix a typo mid-word; typing and Backspace act at the caret.
public struct CompositionBuffer: Sendable, Equatable {
    public private(set) var text: String
    public private(set) var caret: Int

    public init(text: String = "", caret: Int? = nil) {
        self.text = text
        self.caret = max(0, min(text.count, caret ?? text.count))
    }

    public var isEmpty: Bool { text.isEmpty }

    /// Caret offset in UTF-16 units, as `setMarkedText(selectionRange:)` expects.
    public var caretUTF16Offset: Int {
        String(text.prefix(caret)).utf16.count
    }

    /// No real word comes close; the cap keeps a stuck key from feeding the
    /// rule transliterator an input deep enough to overflow its stack.
    public static let maxLength = 64

    /// Returns false, changing nothing, when the buffer is full.
    @discardableResult
    public mutating func insert(_ ch: Character) -> Bool {
        guard text.count < Self.maxLength else { return false }
        let idx = text.index(text.startIndex, offsetBy: caret)
        text.insert(ch, at: idx)
        caret += 1
        return true
    }

    /// Deletes the character before the caret. No-op at the start.
    public mutating func deleteBackward() {
        guard caret > 0 else { return }
        let idx = text.index(text.startIndex, offsetBy: caret - 1)
        text.remove(at: idx)
        caret -= 1
    }

    /// Moves the caret by `delta` characters, clamped to the buffer.
    public mutating func moveCaret(by delta: Int) {
        caret = max(0, min(text.count, caret + delta))
    }
}

public enum CompositionState: Sendable, Equatable {
    case idle
    case composing(buffer: CompositionBuffer, candidates: CandidateLookup, selectedIndex: Int)

    public var hasBuffer: Bool {
        if case .composing(let b, _, _) = self { return !b.isEmpty }
        return false
    }

    public var buffer: String {
        if case .composing(let b, _, _) = self { return b.text }
        return ""
    }
}

/// The candidates for the buffer as it stands. `pending` means the lookup
/// hasn't returned, which is not the same as there being no candidates.
public enum CandidateLookup: Sendable, Equatable {
    case pending
    case ready([Candidate])
}
