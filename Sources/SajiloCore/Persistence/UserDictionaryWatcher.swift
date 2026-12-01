import Foundation

/// Watches the user dictionary and calls `onChange` (debounced) after edits.
/// While the file is missing it watches the parent directory (or, if that
/// is missing too, polls) and fires `onChange` once the file reappears.
/// All mutable state is confined to `queue`.
public final class UserDictionaryWatcher: @unchecked Sendable {
    private let url: URL
    private let onChange: @Sendable () -> Void
    private let debounce: DispatchTimeInterval
    private let pollInterval: DispatchTimeInterval
    private let queue = DispatchQueue(label: "Sajilo.UserDictionaryWatcher")
    private var running = false
    private var fileSource: DispatchSourceFileSystemObject?
    private var directorySource: DispatchSourceFileSystemObject?
    private var pendingPoll: DispatchWorkItem?
    private var pendingChange: DispatchWorkItem?

    /// - Parameter pollInterval: how often to look for the file when its
    ///   parent directory is missing too and so cannot be watched.
    public init(
        url: URL,
        debounce: DispatchTimeInterval = .milliseconds(200),
        pollInterval: DispatchTimeInterval = .seconds(2),
        onChange: @escaping @Sendable () -> Void
    ) {
        self.url = url
        self.debounce = debounce
        self.pollInterval = pollInterval
        self.onChange = onChange
    }

    public func start() {
        queue.async {
            self.running = true
            self.ensureFileExists()
            if !self.watchFile() { self.awaitReappearance() }
        }
    }

    public func stop() {
        queue.async { self.stopOnQueue() }
    }

    /// Never creates the file: doing so could race an editor that deletes
    /// and then recreates it.
    private func awaitReappearance() {
        guard running, fileSource == nil else { return }
        if directorySource == nil { watchDirectory() }
        // Checked after the directory watch is in place, so a file created
        // in between is not missed.
        if watchFile() {
            directorySource?.cancel()
            directorySource = nil
            pendingPoll?.cancel()
            pendingPoll = nil
            scheduleChange()
        } else if directorySource != nil {
            pendingPoll?.cancel()
            pendingPoll = nil
        } else {
            if pendingPoll == nil {
                Log.dict.error("UserDictionaryWatcher: cannot watch \(self.url.deletingLastPathComponent().path, privacy: .public); polling")
            }
            pendingPoll?.cancel()
            let poll = DispatchWorkItem { [weak self] in self?.awaitReappearance() }
            pendingPoll = poll
            queue.asyncAfter(deadline: .now() + pollInterval, execute: poll)
        }
    }

    private func watchFile() -> Bool {
        fileSource = makeSource(
            path: url.path, events: [.write, .extend, .delete, .rename]
        ) { [weak self] src, events in
            guard let self, src === self.fileSource else { return }
            // Editors that save atomically replace the file; the old
            // descriptor then points at the unlinked inode, so re-open.
            if !events.isDisjoint(with: [.delete, .rename]) {
                src.cancel()
                self.fileSource = nil
                self.awaitReappearance()
            }
            self.scheduleChange()
        }
        return fileSource != nil
    }

    private func watchDirectory() {
        directorySource = makeSource(
            path: url.deletingLastPathComponent().path, events: [.write, .delete, .rename]
        ) { [weak self] src, events in
            guard let self, src === self.directorySource else { return }
            if !events.isDisjoint(with: [.delete, .rename]) {
                src.cancel()
                self.directorySource = nil
            }
            self.awaitReappearance()
        }
    }

    private func makeSource(
        path: String,
        events: DispatchSource.FileSystemEvent,
        handler: @escaping (DispatchSourceFileSystemObject, DispatchSource.FileSystemEvent) -> Void
    ) -> DispatchSourceFileSystemObject? {
        let fd = open(path, O_EVTONLY)
        guard fd >= 0 else { return nil }
        let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: events, queue: queue)
        src.setEventHandler { [weak src] in
            guard let src else { return }
            handler(src, src.data)
        }
        src.setCancelHandler { close(fd) }
        src.resume()
        // A delete or replace between open() and resume() raises no event,
        // so make sure the path still names the inode being watched.
        var opened = stat(), current = stat()
        guard fstat(fd, &opened) == 0, stat(path, &current) == 0,
              opened.st_dev == current.st_dev, opened.st_ino == current.st_ino else {
            src.cancel()
            return nil
        }
        return src
    }

    private func stopOnQueue() {
        running = false
        fileSource?.cancel()
        fileSource = nil
        directorySource?.cancel()
        directorySource = nil
        pendingPoll?.cancel()
        pendingPoll = nil
        pendingChange?.cancel()
        pendingChange = nil
    }

    private func scheduleChange() {
        pendingChange?.cancel()
        let work = DispatchWorkItem { [onChange] in onChange() }
        pendingChange = work
        queue.asyncAfter(deadline: .now() + debounce, execute: work)
    }

    private func ensureFileExists() {
        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: Data(), attributes: nil)
        }
    }

    deinit {
        fileSource?.cancel()
        directorySource?.cancel()
        pendingPoll?.cancel()
        pendingChange?.cancel()
    }
}
