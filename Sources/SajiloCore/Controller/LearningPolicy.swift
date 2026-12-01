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
/// password field or `sudo` prompt has focus, whichever app owns it.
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
