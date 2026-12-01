import Foundation
import GRDB

/// Opens the learner database so that a damaged file never costs the user
/// their input method: the worst case is learning that lasts one session.
public enum LearnerStore {
    public enum Outcome: Equatable, Sendable {
        case opened
        case recovered(quarantined: URL)
        case inMemory
    }

    /// Throws only if even an in-memory database cannot be created.
    public static func open(at url: URL, now: Date = Date()) throws -> (learner: UserLearner, outcome: Outcome) {
        do {
            return (try UserLearner(databaseURL: url), .opened)
        } catch let error as DatabaseError
            where [.SQLITE_NOTADB, .SQLITE_CORRUPT].contains(error.resultCode.primaryResultCode) {
            Log.learner.error("Learner DB is damaged: \(error.localizedDescription, privacy: .public)")
            let quarantined = url.deletingLastPathComponent()
                .appendingPathComponent("learner.corrupt-\(Int(now.timeIntervalSince1970)).sqlite")
            do {
                try quarantine(url, to: quarantined)
                let learner = try UserLearner(databaseURL: url)
                Log.learner.error("Moved damaged learner DB to \(quarantined.path, privacy: .public)")
                return (learner, .recovered(quarantined: quarantined))
            } catch {
                Log.learner.error("Learner DB recovery failed: \(error.localizedDescription, privacy: .public)")
            }
        } catch {
            Log.learner.error("Learner DB open failed: \(error.localizedDescription, privacy: .public)")
        }
        Log.learner.error("Learning is in memory for this session only")
        return (try UserLearner(inMemory: true), .inMemory)
    }

    /// Sidecar journals move too: a hot journal left beside the fresh
    /// database would be replayed into it.
    private static func quarantine(_ url: URL, to destination: URL) throws {
        let fm = FileManager.default
        try fm.moveItem(at: url, to: destination)
        for suffix in ["-journal", "-wal", "-shm"] {
            let sidecar = URL(fileURLWithPath: url.path + suffix)
            guard fm.fileExists(atPath: sidecar.path) else { continue }
            try? fm.moveItem(at: sidecar, to: URL(fileURLWithPath: destination.path + suffix))
        }
    }
}
