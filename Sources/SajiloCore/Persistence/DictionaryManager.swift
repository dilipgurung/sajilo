import Foundation
import os

public final class DictionaryManager: DictionarySource, Sendable {
    private struct Tries: Sendable {
        let system: Trie
        var user: Trie
    }

    private let userDictURL: URL?
    private let tries: OSAllocatedUnfairLock<Tries>
    private let completionLimit: Int

    /// Frequency given to user-dictionary rows that omit the column —
    /// above every system entry (seed lemmas ship at 100,000).
    public static let userDefaultFrequency = 200_000

    /// - Parameter completionLimit: max prefix completions returned per
    ///   dictionary on each lookup; exact matches are always returned.
    public init(
        systemDictURL: URL,
        userDictURL: URL?,
        completionLimit: Int = 32
    ) throws {
        self.userDictURL = userDictURL
        self.completionLimit = completionLimit
        let system = try Self.loadSystemTrie(from: systemDictURL)
        let user = Self.loadUserTrie(from: userDictURL)
        self.tries = OSAllocatedUnfairLock(initialState: Tries(system: system, user: user))
    }

    /// Keys are stored lowercase, so lookup ignores case.
    public func candidates(for prefix: String) -> [Candidate] {
        let prefix = prefix.lowercased()
        return tries.withLock { [completionLimit] in
            $0.system.lookup(prefix: prefix, completionLimit: completionLimit)
                + $0.user.lookup(prefix: prefix, completionLimit: completionLimit)
        }
    }

    /// A missing, unreadable or undecodable file leaves the user
    /// dictionary empty; the error is logged, never thrown.
    public func reloadUserDictionary() {
        // Loading under the lock stops an older read from replacing a newer one.
        tries.withLock { [userDictURL] in
            $0.user = Self.loadUserTrie(from: userDictURL)
        }
    }

    // Parsing the TSV (~130 ms for 30k rows in release) is faster than
    // decoding a serialized trie, so there is no on-disk cache.
    private static func loadSystemTrie(from url: URL) throws -> Trie {
        var trie = Trie()
        var loaded = 0
        var skipped = 0
        let raw = try decodeTSV(Data(contentsOf: url), url: url)
        parseTSV(raw) { input, output, freq in
            let cand = Candidate(
                output: output.precomposedStringWithCanonicalMapping,
                romanInput: input,
                baseFrequency: freq ?? 1,
                source: .system
            )
            trie.insert(key: input.lowercased(), value: cand)
            loaded += 1
        } onSkip: { _ in skipped += 1 }
        Log.dict.info("System dict: loaded \(loaded), skipped \(skipped)")
        return trie
    }

    private static func loadUserTrie(from url: URL?) -> Trie {
        guard let url,
              FileManager.default.fileExists(atPath: url.path) else { return Trie() }
        let raw: String
        do {
            raw = try decodeTSV(Data(contentsOf: url), url: url)
        } catch {
            Log.dict.error("User dict not loaded: \(error.localizedDescription, privacy: .public)")
            return Trie()
        }
        var trie = Trie()
        var skipped = 0
        parseTSV(raw) { input, output, freq in
            let cand = Candidate(
                output: output.precomposedStringWithCanonicalMapping,
                romanInput: input,
                baseFrequency: freq ?? userDefaultFrequency,
                source: .user
            )
            trie.insert(key: input.lowercased(), value: cand)
        } onSkip: { _ in skipped += 1 }
        if skipped > 0 { Log.dict.warning("User dict: skipped \(skipped) malformed rows") }
        return trie
    }

    struct UndecodableFile: LocalizedError {
        let url: URL
        var errorDescription: String? { "\(url.path) is neither UTF-8 nor UTF-16 with a BOM" }
    }

    /// UTF-8 (BOM optional), else UTF-16 only when a BOM says so: without
    /// one, almost any byte sequence decodes as UTF-16 garbage.
    static func decodeTSV(_ data: Data, url: URL) throws -> String {
        let utf8BOM: [UInt8] = [0xEF, 0xBB, 0xBF]
        let body = data.starts(with: utf8BOM) ? data.dropFirst(utf8BOM.count) : data[...]
        if let text = String(data: body, encoding: .utf8) { return text }
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]),
           let text = String(data: data, encoding: .utf16) {
            return text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
        }
        throw UndecodableFile(url: url)
    }

    private static func parseTSV(
        _ raw: String,
        onRow: (_ input: String, _ output: String, _ freq: Int?) -> Void,
        onSkip: (_ line: String) -> Void
    ) {
        // "\r\n" is a single Character in Swift, so it needs its own case.
        let lines = raw.split(omittingEmptySubsequences: true) {
            $0 == "\n" || $0 == "\r\n" || $0 == "\r"
        }
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }
            let parts = trimmed.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard parts.count >= 2 else { onSkip(trimmed); continue }
            let input = parts[0].trimmingCharacters(in: .whitespaces)
            let output = parts[1]
            guard !input.isEmpty, !output.isEmpty,
                  !containsControlCharacter(input), !containsControlCharacter(output)
            else { onSkip(trimmed); continue }
            var freq: Int? = nil
            if parts.count >= 3 {
                let f = parts[2].trimmingCharacters(in: .whitespaces)
                if !f.isEmpty {
                    if let parsed = Int(f) {
                        freq = parsed
                    } else {
                        // Malformed frequency: keep the row but use default
                        Log.dict.warning("Malformed frequency on line, using default: \(trimmed)")
                    }
                }
            }
            onRow(input, output, freq)
        }
    }

    private static func containsControlCharacter(_ s: String) -> Bool {
        s.unicodeScalars.contains { $0.properties.generalCategory == .control }
    }
}
