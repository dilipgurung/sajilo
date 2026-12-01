import XCTest
@testable import SajiloCore

final class LearnerStoreTests: XCTestCase {
    private var tmpDir: URL!
    private var dbURL: URL { tmpDir.appendingPathComponent("learner.sqlite") }
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    override func setUpWithError() throws {
        tmpDir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("LearnerStoreTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let dir = tmpDir { try? FileManager.default.removeItem(at: dir) }
    }

    func testOpensHealthyDatabaseAndKeepsItsRows() async throws {
        let first = try UserLearner(databaseURL: dbURL)
        await first.record(input: "ghar", output: "घर", source: .system)

        let (learner, outcome) = try LearnerStore.open(at: dbURL, now: now)
        XCTAssertEqual(outcome, .opened)
        let boosts = await learner.boostScores(for: "ghar")
        XCTAssertEqual(boosts.mapValues(\.userFrequency), ["घर": 1])
    }

    func testQuarantinesNonDatabaseFileAndStartsFresh() async throws {
        let garbage = Data("this is not a sqlite database, just text".utf8)
        try garbage.write(to: dbURL)

        let (learner, outcome) = try LearnerStore.open(at: dbURL, now: now)
        let quarantined = tmpDir.appendingPathComponent("learner.corrupt-1700000000.sqlite")
        XCTAssertEqual(outcome, .recovered(quarantined: quarantined))
        XCTAssertEqual(try Data(contentsOf: quarantined), garbage)

        await learner.record(input: "ghar", output: "घर", source: .system)
        let reopened = try UserLearner(databaseURL: dbURL)
        let boosts = await reopened.boostScores(for: "ghar")
        XCTAssertEqual(
            boosts.mapValues(\.userFrequency), ["घर": 1],
            "the fresh database lives on disk at the original path"
        )
    }

    func testOtherOpenErrorsLeaveThePathAloneAndFallBackToMemory() async throws {
        try FileManager.default.createDirectory(at: dbURL, withIntermediateDirectories: false)
        let marker = dbURL.appendingPathComponent("keep.txt")
        try Data("keep".utf8).write(to: marker)

        let (learner, outcome) = try LearnerStore.open(at: dbURL, now: now)
        XCTAssertEqual(outcome, .inMemory)
        XCTAssertEqual(try Data(contentsOf: marker), Data("keep".utf8))
        XCTAssertEqual(
            try FileManager.default.contentsOfDirectory(atPath: tmpDir.path),
            ["learner.sqlite"]
        )

        await learner.record(input: "ghar", output: "घर", source: .system)
        let boosts = await learner.boostScores(for: "ghar")
        XCTAssertEqual(boosts.mapValues(\.userFrequency), ["घर": 1])
    }

    func testMissingParentDirectoryFallsBackToMemory() async throws {
        let url = tmpDir.appendingPathComponent("missing/learner.sqlite")
        let (learner, outcome) = try LearnerStore.open(at: url, now: now)
        XCTAssertEqual(outcome, .inMemory)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.deletingLastPathComponent().path))

        await learner.record(input: "ghar", output: "घर", source: .system)
        let boosts = await learner.boostScores(for: "ghar")
        XCTAssertEqual(boosts.mapValues(\.userFrequency), ["घर": 1])
    }
}
