import Foundation
import AppKit

/// What composition needs from the text field it types into.
@MainActor
public protocol HostTextField {
    func insertText(_ text: String)
    /// `caretOffset` is in UTF-16 units from the start of `text`.
    func setMarkedText(_ text: String, caretOffset: Int)
    func clearMarkedText()
    /// Up to `utf16Length` units immediately before the caret, or nil when
    /// the client can't report its selection or text (Electron, some Java).
    func textBeforeCaret(utf16Length: Int) -> String?
    func caretRect() -> NSRect
}

@MainActor
public protocol CandidatePanel {
    func show(candidates: [Candidate], selectedIndex: Int, near caret: NSRect)
    func hide()
    func updateSelection(_ index: Int)
}

extension CandidateWindow: CandidatePanel {}

public protocol CandidateEngine: Sendable {
    func candidates(for romanInput: String, limit: Int) async -> [Candidate]
    /// Must return what `candidates(for:limit:)` would.
    func candidatesNow(for romanInput: String, limit: Int) -> [Candidate]
    func recordSelection(input: String, output: String, source: Candidate.Source) async
}

extension SuggestionEngine: CandidateEngine {}

/// Turns key presses into marked text, candidate lookups and commits.
@MainActor
public final class Composer {
    private(set) var state: CompositionState = .idle
    private let panel: CandidatePanel
    private let engine: () -> (any CandidateEngine)?
    private let learning: LearningPolicy
    /// The in-flight candidate lookup, exposed so tests can await it.
    private(set) var pendingLookup: Task<Void, Never>?
    /// The last character this composer put into the document, kept only
    /// while nothing else can have moved the caret since. It decides a dot
    /// run's context before the document is asked, because some clients
    /// report their text late or not at all.
    private var lastInserted: Character?
    private static let windowSize = 9

    public init(
        panel: CandidatePanel,
        engine: @escaping () -> (any CandidateEngine)?,
        learning: LearningPolicy
    ) {
        self.panel = panel
        self.engine = engine
        self.learning = learning
    }

    /// Returns true when the key was consumed.
    public func handle(
        characters: String?,
        modifierFlags: NSEvent.ModifierFlags,
        in field: HostTextField
    ) -> Bool {
        let consumed = route(characters ?? "", modifierFlags, in: field)
        // The app handles the key, and may move the caret or insert text.
        if !consumed { lastInserted = nil }
        return consumed
    }

    /// Commits the highlighted candidate, the raw buffer or the dot run, and
    /// goes idle. The app asked for this, not the user, so it teaches the
    /// learner nothing.
    public func commit(in field: HostTextField) {
        if case .dotRun(let run) = state {
            insert(run.text, in: field)
            reset()
        } else {
            finishLookup(in: field)
            commitSelectedAndReset(in: field, trigger: .implicit)
        }
        lastInserted = nil
    }

    public func cancel(in field: HostTextField) {
        field.clearMarkedText()
        reset()
        lastInserted = nil
    }

    private func route(_ characters: String, _ modifierFlags: NSEvent.ModifierFlags, in field: HostTextField) -> Bool {
        if case .dotRun(let run) = state {
            return dotRunKey(run, characters, modifierFlags, in: field)
        }
        if !state.hasBuffer, idleKey(characters, modifierFlags, in: field) {
            return true
        }
        let action = KeyEventRouter.classify(
            characters: characters,
            modifierFlags: modifierFlags,
            hasComposition: state.hasBuffer
        )
        return process(action, modifierFlags, in: field)
    }

    /// Keys with a meaning of their own while nothing is composed. Returns
    /// false, doing nothing, for any other key. Caps Lock (English mode)
    /// and shortcuts skip them all.
    private func idleKey(_ characters: String, _ modifierFlags: NSEvent.ModifierFlags, in field: HostTextField) -> Bool {
        guard !KeyEventRouter.isEnglishMode(modifierFlags), !KeyEventRouter.isShortcut(modifierFlags) else {
            return false
        }
        if characters == "." {
            let previous = lastInserted ?? field.textBeforeCaret(utf16Length: 1)?.last
            showDotRun(DotRun(after: previous), in: field)
            return true
        }
        guard let replacement = IdleKeys.replacement(
            for: characters,
            textBeforeCaret: field.textBeforeCaret(utf16Length:)
        ) else { return false }
        insert(replacement, in: field)
        return true
    }

    /// A shortcut leaves the run in place, as it does a composition. `.`
    /// extends it, Backspace shortens it and Escape drops it. Any other key
    /// commits it and then acts as it would in idle.
    private func dotRunKey(
        _ run: DotRun,
        _ characters: String,
        _ modifierFlags: NSEvent.ModifierFlags,
        in field: HostTextField
    ) -> Bool {
        if KeyEventRouter.isShortcut(modifierFlags) { return false }
        var run = run
        switch characters {
        case "." where !KeyEventRouter.isEnglishMode(modifierFlags):
            if run.press() { showDotRun(run, in: field) }
            return true
        case "\u{8}", "\u{7F}":
            if run.unpress() {
                showDotRun(run, in: field)
            } else {
                field.clearMarkedText()
                reset()
            }
            return true
        case "\u{1B}":
            field.clearMarkedText()
            reset()
            return true
        default:
            insert(run.text, in: field)
            reset()
            return route(characters, modifierFlags, in: field)
        }
    }

    private func showDotRun(_ run: DotRun, in field: HostTextField) {
        state = .dotRun(run)
        field.setMarkedText(run.text, caretOffset: run.text.utf16.count)
    }

    private func insert(_ text: String, in field: HostTextField) {
        field.insertText(text)
        lastInserted = text.last
    }

    private func process(_ action: KeyAction, _ modifierFlags: NSEvent.ModifierFlags, in field: HostTextField) -> Bool {
        switch action {
        case .commitSelected, .commitSelectedAndEat, .commitFirst, .selectIndex, .commitSelectedThenInsert:
            finishLookup(in: field)
        default:
            break
        }
        switch action {
        case .appendChar(let ch):
            var buffer = CompositionBuffer()
            if case .composing(let b, _, _) = state { buffer = b }
            if buffer.insert(ch) { update(buffer, in: field) }
            return true
        case .backspace:
            guard case .composing(var buffer, _, _) = state else { return true }
            guard buffer.caret > 0 else { return true }
            buffer.deleteBackward()
            if buffer.isEmpty {
                cancel(in: field)
            } else {
                update(buffer, in: field)
            }
            return true
        case .commitSelected:
            commitSelectedAndReset(in: field)
            return false
        case .commitSelectedAndEat:
            commitSelectedAndReset(in: field)
            return true
        case .commitRaw:
            commitRawAndReset(in: field)
            return true
        case .cancel:
            cancel(in: field)
            return true
        case .commitFirst:
            commitCandidate(at: 0, in: field)
            return true
        case .selectIndex(let i):
            if case .composing(_, .ready(let candidates), _) = state, i < candidates.count {
                commitCandidate(at: i, in: field)
            }
            return true
        case .moveSelection(let delta):
            guard case .composing(let buffer, .ready(let candidates), let selected) = state,
                  !candidates.isEmpty else { return true }
            let index = max(0, min(candidates.count - 1, selected + delta))
            state = .composing(buffer: buffer, candidates: .ready(candidates), selectedIndex: index)
            panel.updateSelection(index)
            return true
        case .moveCaret(let delta):
            guard case .composing(var buffer, let candidates, let selected) = state else { return true }
            buffer.moveCaret(by: delta)
            // The text is unchanged, so the candidates stay valid.
            state = .composing(buffer: buffer, candidates: candidates, selectedIndex: selected)
            field.setMarkedText(buffer.text, caretOffset: buffer.caretUTF16Offset)
            return true
        case .commitSelectedThenInsert(let s):
            commitSelectedAndReset(in: field)
            if !idleKey(s, modifierFlags, in: field) { insert(s, in: field) }
            return true
        case .passThrough:
            return false
        }
    }

    private func update(_ buffer: CompositionBuffer, in field: HostTextField) {
        state = .composing(buffer: buffer, candidates: .pending, selectedIndex: 0)
        field.setMarkedText(buffer.text, caretOffset: buffer.caretUTF16Offset)
        scheduleLookup(buffer.text, in: field)
    }

    private func commitCandidate(at index: Int, in field: HostTextField, trigger: CommitTrigger = .chosen) {
        guard case .composing(let buffer, .ready(let candidates), _) = state else { return }
        guard index >= 0, index < candidates.count else {
            commitRawAndReset(in: field)
            return
        }
        let chosen = candidates[index]
        insert(chosen.output, in: field)
        if learning.shouldRecord(trigger), let engine = engine() {
            let input = buffer.text
            Task { await engine.recordSelection(input: input, output: chosen.output, source: chosen.source) }
        }
        reset()
    }

    private func commitSelectedAndReset(in field: HostTextField, trigger: CommitTrigger = .chosen) {
        guard case .composing(let buffer, .ready(let candidates), let selected) = state else { return }
        if selected < candidates.count {
            commitCandidate(at: selected, in: field, trigger: trigger)
        } else {
            insert(buffer.text, in: field)
            reset()
        }
    }

    private func commitRawAndReset(in field: HostTextField) {
        guard case .composing(let buffer, _, _) = state else { return }
        insert(buffer.text, in: field)
        reset()
    }

    private func reset() {
        state = .idle
        panel.hide()
    }

    private func scheduleLookup(_ text: String, in field: HostTextField) {
        guard let engine = engine() else { return }
        pendingLookup?.cancel()
        pendingLookup = Task { [weak self] in
            let results = await engine.candidates(for: text, limit: Self.windowSize)
            guard let self, !Task.isCancelled,
                  case .composing(let current, .pending, _) = self.state, current.text == text else { return }
            self.show(results, for: current, in: field)
        }
    }

    /// A commit can't wait for the async lookup, and must commit what it
    /// would have had the lookup already returned.
    private func finishLookup(in field: HostTextField) {
        guard case .composing(let buffer, .pending, _) = state else { return }
        pendingLookup?.cancel()
        show(engine()?.candidatesNow(for: buffer.text, limit: Self.windowSize) ?? [], for: buffer, in: field)
    }

    private func show(_ results: [Candidate], for buffer: CompositionBuffer, in field: HostTextField) {
        state = .composing(buffer: buffer, candidates: .ready(results), selectedIndex: 0)
        if results.isEmpty {
            panel.hide()
        } else {
            panel.show(candidates: results, selectedIndex: 0, near: field.caretRect())
        }
    }
}

/// Keys that act on already-committed text while nothing is being composed.
enum IdleKeys {
    /// The text to insert instead of `characters`, or nil to let the key
    /// through. `textBeforeCaret` is only called for keys that need it.
    static func replacement(
        for characters: String,
        textBeforeCaret: (_ utf16Length: Int) -> String?
    ) -> String? {
        switch characters {
        case "|":
            return "।"
        // Combining marks attach to the akshara directly, never across a space.
        case "\\":
            return startsWithDevanagariLetter(textBeforeCaret(1)) ? "्" : nil
        case "*":
            return startsWithDevanagariLetter(textBeforeCaret(1)) ? "ं" : nil
        default:
            guard characters.count == 1,
                  let digit = characters.first?.wholeNumberValue, (0...9).contains(digit) else { return nil }
            return devanagariDigit(digit)
        }
    }

    static func devanagariDigit(_ d: Int) -> String {
        ["०", "१", "२", "३", "४", "५", "६", "७", "८", "९"][d]
    }

    /// The Devanagari block minus the danda, double danda and digits, which
    /// end or sit outside a word, so `5*3` gives `५*३`.
    private static func isDevanagariLetter(_ c: Character) -> Bool {
        guard let v = c.unicodeScalars.first?.value else { return false }
        return (0x0900...0x097F).contains(v) && !(0x0964...0x096F).contains(v)
    }

    private static func startsWithDevanagariLetter(_ text: String?) -> Bool {
        text?.first.map(isDevanagariLetter) ?? false
    }
}
