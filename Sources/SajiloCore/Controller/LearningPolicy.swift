import Foundation
import Carbon

/// The learner switches the input menu changes, kept in UserDefaults so they
/// survive restarts.
public struct LearningSettings {
    static let pausedKey = "learningPaused"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var isPaused: Bool {
        get { defaults.bool(forKey: Self.pausedKey) }
        nonmutating set { defaults.set(newValue, forKey: Self.pausedKey) }
    }
}

public enum CommitTrigger: Sendable {
    /// Space, Return, Tab, a digit or punctuation: the user picked the word.
    case chosen
    /// The app ended composition (switching apps, clicking elsewhere).
    case implicit
}

/// Decides whether a commit teaches the learner. Secure input is on while a
/// secure text field has focus, or while an app such as Terminal has turned
/// on Secure Keyboard Entry; a plain `sudo` prompt doesn't enable it, which
/// is why Pause Learning and Clear Learned Words exist.
@MainActor
public struct LearningPolicy {
    private let settings: LearningSettings
    private let isSecureInputEnabled: () -> Bool

    public init(
        settings: LearningSettings = LearningSettings(),
        isSecureInputEnabled: @escaping () -> Bool = { IsSecureEventInputEnabled() }
    ) {
        self.settings = settings
        self.isSecureInputEnabled = isSecureInputEnabled
    }

    func shouldRecord(_ trigger: CommitTrigger) -> Bool {
        trigger == .chosen && !settings.isPaused && !isSecureInputEnabled()
    }
}
