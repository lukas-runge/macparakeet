import FluidAudio
import XCTest

@testable import MacParakeetCore

final class ParakeetUnknownTokenRepairTests: XCTestCase {
    func testUnknownTokenAttachedToWordBecomesPlus() {
        XCTAssertEqual(
            ParakeetUnknownTokenRepair.repair("Disney<unk>, Rust oder C<unk> und ABC<unk>."),
            "Disney+, Rust oder C++ und ABC+.")
    }

    func testSeparateUnknownTokenStaysUnchanged() {
        XCTAssertEqual(
            ParakeetUnknownTokenRepair.repair("unter <unk> 5 und <unk>"), "unter <unk> 5 und <unk>")
    }

    func testWordTimingsMatchRepairedText() {
        let pieces = ["▁Dis", "ney", "<unk>", "▁und", "▁C", "<unk>", ",", "▁", "<unk>", "▁5"]
        let timings = pieces.enumerated().map { index, piece in
            TokenTiming(
                token: piece, tokenId: index, startTime: Double(index), endTime: Double(index) + 1, confidence: 1)
        }
        let result = ParakeetUnknownTokenRepair.repair(
            ASRResult(
                text: "Disney<unk> und C<unk>, <unk> 5", confidence: 1, duration: 10, processingTime: 1,
                tokenTimings: timings))
        XCTAssertEqual(result.text, "Disney+ und C++, <unk> 5")
        XCTAssertEqual(
            STTWordTimingBuilder.words(from: result.tokenTimings).map(\.word),
            ["Disney+", "und", "C++,", "<unk>", "5"])
        XCTAssertEqual(result.tokenTimings?.map(\.startTime), timings.map(\.startTime))
    }
}
