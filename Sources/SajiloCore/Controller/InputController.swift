import Foundation
import AppKit
@preconcurrency import InputMethodKit

// IMK calls every override on the main thread, but the superclass declares
// them nonisolated, so each one asserts main-actor isolation itself.
@objc(SajiloController)
public final class InputController: IMKInputController {
    private let composer: Composer

    public override init!(server: IMKServer!, delegate: Any!, client inputClient: Any!) {
        composer = MainActor.assumeIsolated {
            IMEServices.shared.bootstrap()
            return Composer(panel: CandidateWindow(), engine: { IMEServices.shared.engine },
                            learning: LearningPolicy())
        }
        super.init(server: server, delegate: delegate, client: inputClient)
        Log.controller.debug("InputController init")
    }

    public override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        guard let event, event.type == .keyDown else { return false }
        let characters = event.characters
        let modifierFlags = event.modifierFlags
        let field = IMKTextField(sender)
        let composer = composer
        return MainActor.assumeIsolated {
            composer.handle(characters: characters, modifierFlags: modifierFlags, in: field)
        }
    }

    public override func deactivateServer(_ sender: Any!) {
        Log.controller.debug("deactivateServer — committing buffer")
        commit(in: IMKTextField(sender))
    }

    public override func commitComposition(_ sender: Any!) {
        commit(in: IMKTextField(sender))
    }

    private func commit(in field: IMKTextField) {
        let composer = composer
        MainActor.assumeIsolated { composer.commit(in: field) }
    }

    public override func cancelComposition() {
        let field = IMKTextField(client())
        let composer = composer
        MainActor.assumeIsolated { composer.cancel(in: field) }
    }

    public override func menu() -> NSMenu! {
        let menu = NSMenu(title: "Sajilo")
        // Informational header (no action, so AppKit shows it disabled).
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let about = NSMenuItem(
            title: version.map { "Sajilo \($0)" } ?? "Sajilo",
            action: nil,
            keyEquivalent: ""
        )
        let openUserDict = NSMenuItem(
            title: "Open User Dictionary…",
            action: #selector(openUserDictionary(_:)),
            keyEquivalent: ""
        )
        openUserDict.target = self

        let pause = NSMenuItem(
            title: "Pause Learning",
            action: #selector(togglePauseLearning(_:)),
            keyEquivalent: ""
        )
        pause.target = self
        pause.state = LearningSettings().isPaused ? .on : .off

        // Choosing the submenu item is the confirmation: an alert from a
        // background-only process can open behind the frontmost window.
        let clearNow = NSMenuItem(title: "Clear Now", action: #selector(clearLearnedWords(_:)), keyEquivalent: "")
        clearNow.target = self
        let clearMenu = NSMenu(title: "Clear Learned Words")
        clearMenu.addItem(clearNow)
        let clear = NSMenuItem(title: "Clear Learned Words", action: nil, keyEquivalent: "")
        clear.submenu = clearMenu

        menu.addItem(about)
        menu.addItem(.separator())
        menu.addItem(openUserDict)
        menu.addItem(.separator())
        menu.addItem(pause)
        menu.addItem(clear)
        return menu
    }

    public override func recognizedEvents(_ sender: Any!) -> Int {
        Int(NSEvent.EventTypeMask.keyDown.rawValue)
    }

    @objc private func togglePauseLearning(_ sender: Any?) {
        let settings = LearningSettings()
        settings.isPaused.toggle()
    }

    @objc private func clearLearnedWords(_ sender: Any?) {
        MainActor.assumeIsolated {
            guard let learner = IMEServices.shared.learner else { return }
            Task {
                do { try await learner.clear() } catch {
                    Log.learner.error("clear failed: \(error.localizedDescription, privacy: .public)")
                }
            }
        }
    }

    @objc private func openUserDictionary(_ sender: Any?) {
        let url = Paths.userDictionary
        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: Data(), attributes: nil)
        }
        NSWorkspace.shared.open(url)
    }
}
