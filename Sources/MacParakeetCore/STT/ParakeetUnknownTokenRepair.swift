import FluidAudio
import Foundation

/// Restores the plus sign in Parakeet TDT output.
///
/// The TDT vocabulary has no `+`, so "Disney Plus" and "C++" come out as `Disney<unk>` and
/// `C<unk>`. Only an unknown token attached to a word is a plus sign. A separate one can stand
/// for other missing symbols such as `§`, so it stays unchanged.
enum ParakeetUnknownTokenRepair {
    private static let unknown = "<unk>"

    static func repair(_ result: ASRResult) -> ASRResult {
        guard result.text.contains(unknown) else { return result }
        return ASRResult(
            text: repair(result.text),
            confidence: result.confidence,
            duration: result.duration,
            processingTime: result.processingTime,
            tokenTimings: result.tokenTimings.map(repair),
            performanceMetrics: result.performanceMetrics,
            ctcDetectedTerms: result.ctcDetectedTerms,
            ctcAppliedTerms: result.ctcAppliedTerms
        )
    }

    static func repair(_ text: String) -> String {
        text
            .replacingOccurrences(
                of: #"(?<![\p{L}\p{N}])C<unk>"#, with: "C++", options: .regularExpression)
            .replacingOccurrences(
                of: #"(?<=[\p{L}\p{N}])<unk>"#, with: "+", options: .regularExpression)
    }

    static func repair(_ timings: [TokenTiming]) -> [TokenTiming] {
        var word = ""
        return timings.map { timing in
            let piece = timing.token.replacingOccurrences(of: "▁", with: " ")
            let repaired = repair(word + piece)
            guard piece == unknown, repaired != word + piece else {
                word = String((word + piece).split(separator: " ", omittingEmptySubsequences: false).last ?? "")
                return timing
            }
            let replacement = String(repaired.dropFirst(word.count))
            word = repaired
            return TokenTiming(
                token: replacement, tokenId: timing.tokenId, startTime: timing.startTime,
                endTime: timing.endTime, confidence: timing.confidence)
        }
    }
}
