import XCTest
@testable import SajiloCore

final class UserDictionaryWatcherTests: XCTestCase {
    func testFiresAfterWriteAndSurvivesAtomicReplace() throws {
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("watcher-\(UUID().uuidString).tsv")
        defer { try? FileManager.default.removeItem(at: url) }

        let first = expectation(description: "change after in-place write")
        let second = expectation(description: "change after atomic replace")
        let counter = Counter()
        let watcher = UserDictionaryWatcher(url: url, debounce: .milliseconds(50)) {
            switch counter.increment() {
            case 1: first.fulfill()
            case 2: second.fulfill()
            default: break
            }
        }
        watcher.start()
        Thread.sleep(forTimeInterval: 0.2)

        let handle = try FileHandle(forWritingTo: url)
        handle.write(Data("a\tअ\n".utf8))
        try handle.close()
        wait(for: [first], timeout: 2)

        // Atomic save (write temp + rename over), as most editors do.
        try "b\tब\n".write(to: url, atomically: true, encoding: .utf8)
        wait(for: [second], timeout: 2)
        watcher.stop()
    }
}

extension UserDictionaryWatcherTests {
    func testFiresWhenFileReappearsAfterDebounce() throws {
        try assertFiresAfterRecreate(missingFor: 0.3)
    }

    /// The watcher used to retry re-opening for 2 s and then stop for good.
    func testFiresWhenFileReappearsAfterFormerRetryWindow() throws {
        try assertFiresAfterRecreate(missingFor: 2.5)
    }

    func testFiresWhenParentDirectoryAndFileReappear() throws {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("watcher-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("user_dict.tsv")
        try Data("a\tअ\n".utf8).write(to: url)

        let recreated = expectation(description: "change after the directory and file reappear")
        let watcher = UserDictionaryWatcher(
            url: url, debounce: .milliseconds(50), pollInterval: .milliseconds(50)
        ) {
            if (try? String(contentsOf: url, encoding: .utf8)) == "b\tब\n" {
                recreated.fulfill()
            }
        }
        watcher.start()
        defer { watcher.stop() }
        Thread.sleep(forTimeInterval: 0.2)

        try FileManager.default.removeItem(at: dir)
        Thread.sleep(forTimeInterval: 0.3)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        Thread.sleep(forTimeInterval: 0.3)
        try Data("b\tब\n".utf8).write(to: url)
        wait(for: [recreated], timeout: 5)
    }

    private func assertFiresAfterRecreate(missingFor gap: TimeInterval) throws {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("watcher-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("user_dict.tsv")
        try Data("a\tअ\n".utf8).write(to: url)

        let recreated = expectation(description: "change after the file reappears")
        let watcher = UserDictionaryWatcher(url: url, debounce: .milliseconds(50)) {
            if (try? String(contentsOf: url, encoding: .utf8)) == "b\tब\n" {
                recreated.fulfill()
            }
        }
        watcher.start()
        defer { watcher.stop() }
        Thread.sleep(forTimeInterval: 0.2)

        try FileManager.default.removeItem(at: url)
        Thread.sleep(forTimeInterval: gap)
        try Data("b\tब\n".utf8).write(to: url)
        wait(for: [recreated], timeout: 5)
    }
}

private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    func increment() -> Int {
        lock.lock(); defer { lock.unlock() }
        value += 1
        return value
    }
}
