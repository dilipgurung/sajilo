import AppKit
@testable import SajiloCore

enum Key {
    static let space = " "
    static let `return` = "\r"
    static let escape = "\u{1B}"
    static let tab = "\t"
    static let backspace = "\u{7F}"
    static let up = "\u{F700}"
    static let down = "\u{F701}"
    static let left = "\u{F702}"
    static let right = "\u{F703}"
}

/// A text field whose caret sits at the end of `text`. It also plays the
/// app's part for keys the input method lets through, so a test reads like
/// what the user sees.
@MainActor
final class FakeTextField: HostTextField {
    var text = ""
    var marked = ""
    var markedCaret = 0
    /// False models clients that can't report text around the caret.
    var readable = true
    let rect = NSRect(x: 10, y: 20, width: 1, height: 16)

    func insertText(_ s: String) {
        text += s
        marked = ""
    }

    func setMarkedText(_ s: String, caretOffset: Int) {
        marked = s
        markedCaret = caretOffset
    }

    func clearMarkedText() {
        marked = ""
    }

    func textBeforeCaret(utf16Length: Int) -> String? {
        guard readable, !text.isEmpty else { return nil }
        return String(decoding: Array(text.utf16.suffix(utf16Length)), as: UTF16.self)
    }

    func caretRect() -> NSRect { rect }

    func appReceives(_ characters: String, _ modifierFlags: NSEvent.ModifierFlags) {
        if modifierFlags.contains(.command) || modifierFlags.contains(.control) { return }
        switch characters {
        case Key.backspace:
            if !text.isEmpty { text.removeLast() }
        case Key.return, Key.escape, Key.tab:
            break
        default:
            // Function keys (arrows, Forward Delete, Home, …) insert nothing.
            if let v = characters.unicodeScalars.first?.value, (0xF700...0xF8FF).contains(v) { break }
            text += characters
        }
    }
}

@MainActor
final class FakePanel: CandidatePanel {
    private(set) var shown: [String] = []
    private(set) var selectedIndex = 0
    private(set) var isVisible = false
    private(set) var caret = NSRect.zero

    func show(candidates: [Candidate], selectedIndex: Int, near caret: NSRect) {
        shown = candidates.map(\.output)
        self.selectedIndex = selectedIndex
        self.caret = caret
        isVisible = true
    }

    func hide() { isVisible = false }

    func updateSelection(_ index: Int) { selectedIndex = index }
}

struct Selection: Equatable, Sendable {
    let input: String
    let output: String
    var source: Candidate.Source = .system
}

/// Answers lookups from a fixed table. With `holding` set, a lookup waits
/// until the test releases it, to model a slow asynchronous result.
actor FakeEngine: CandidateEngine {
    private let table: [String: [Candidate]]
    private var holding: Bool
    private var waiting: [String: CheckedContinuation<Void, Never>] = [:]
    private var released: Set<String> = []
    private(set) var selections: [Selection] = []
    private var selectionWaiters: [(Int, CheckedContinuation<Void, Never>)] = []

    init(_ table: [String: [String]], holding: Bool = false) {
        self.table = table.mapValues { outputs in
            outputs.map { Candidate(output: $0, romanInput: "", baseFrequency: 0, source: .system) }
        }
        self.holding = holding
    }

    func candidates(for romanInput: String, limit: Int) async -> [Candidate] {
        if holding, !released.contains(romanInput) {
            await withCheckedContinuation { waiting[romanInput] = $0 }
        }
        return candidatesNow(for: romanInput, limit: limit)
    }

    nonisolated func candidatesNow(for romanInput: String, limit: Int) -> [Candidate] {
        Array((table[romanInput] ?? []).prefix(limit))
    }

    func release(_ input: String) {
        released.insert(input)
        waiting.removeValue(forKey: input)?.resume()
    }

    func releaseAll() {
        holding = false
        for waiter in waiting.values { waiter.resume() }
        waiting.removeAll()
    }

    func recordSelection(input: String, output: String, source: Candidate.Source) async {
        selections.append(Selection(input: input, output: output, source: source))
        for (count, waiter) in selectionWaiters where selections.count >= count { waiter.resume() }
        selectionWaiters.removeAll { selections.count >= $0.0 }
    }

    func selections(count: Int) async -> [Selection] {
        if selections.count < count {
            await withCheckedContinuation { selectionWaiters.append((count, $0)) }
        }
        return selections
    }
}

@MainActor
struct Harness {
    let field = FakeTextField()
    let panel = FakePanel()
    let engine: FakeEngine
    let composer: Composer

    init(_ engine: FakeEngine = FakeEngine(Harness.words), learning: LearningPolicy = Harness.learning()) {
        self.engine = engine
        composer = Composer(panel: panel, engine: { engine }, learning: learning)
    }

    /// Learning on, secure input off, settings that touch no real defaults.
    static func learning(
        settings: LearningSettings = LearningSettings(defaults: UserDefaults(suiteName: "SajiloTests.\(UUID())")!),
        secureInput: @escaping () -> Bool = { false }
    ) -> LearningPolicy {
        LearningPolicy(settings: settings, isSecureInputEnabled: secureInput)
    }

    static let words: [String: [String]] = [
        "namaste": ["नमस्ते", "नमस्कार"],
        "dilip": ["दिलिप", "दिलीप"],
        "ram": ["राम", "रम", "रामको"],
    ]

    /// Presses one key, lets the app have it if the composer declines it,
    /// and waits for the candidate lookup it started.
    @discardableResult
    func press(_ characters: String, _ modifierFlags: NSEvent.ModifierFlags = []) async -> Bool {
        let handled = send(characters, modifierFlags)
        await composer.pendingLookup?.value
        return handled
    }

    func type(_ keys: String, _ modifierFlags: NSEvent.ModifierFlags = []) async {
        for ch in keys { await press(String(ch), modifierFlags) }
    }

    /// Like `press`, without waiting for the lookup.
    @discardableResult
    func send(_ characters: String, _ modifierFlags: NSEvent.ModifierFlags = []) -> Bool {
        let handled = composer.handle(characters: characters, modifierFlags: modifierFlags, in: field)
        if !handled { field.appReceives(characters, modifierFlags) }
        return handled
    }

    func sendEach(_ keys: String) {
        for ch in keys { send(String(ch)) }
    }

    var buffer: String {
        guard case .composing(let b, _, _) = composer.state else { return "" }
        return b.text
    }
    /// Nil while the lookup is pending.
    var candidates: [String]? {
        guard case .composing(_, .ready(let c), _) = composer.state else { return nil }
        return c.map(\.output)
    }

    var selectedIndex: Int? {
        guard case .composing(_, _, let i) = composer.state else { return nil }
        return i
    }
}
