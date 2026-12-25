import CoreML
import FluidAudio
import Foundation

/// Installs FluidVoice's Fluid Speech Pro from its pinned Core ML repository into its own cache.
///
/// The package keeps the v3 input and output contract, but its joint has no top-K outputs, so
/// FluidAudio's own loader rejects it. Those outputs only serve language hints, which Parakeet
/// ignores here, so the models are assembled directly instead.
public enum FluidSpeechProModelStore {
    struct File: Sendable {
        let path: String
        let bytes: Int
        let sha256: String

        init(_ path: String, _ bytes: Int, _ sha256: String) {
            self.path = path
            self.bytes = bytes
            self.sha256 = sha256
        }
    }

    enum StoreError: LocalizedError {
        case unsupportedSystem

        var errorDescription: String? { "Fluid Speech Pro requires macOS 15 or later." }
    }

    static let revision = "3b9d38a93d606f84011e5a0a669b7ea146375a22"
    static let directoryName = "fluid-speech-pro-coreml-3b9d38a9"
    static var directory: URL {
        AppPaths.fluidAudioModelsDirURL.appendingPathComponent(directoryName, isDirectory: true)
    }

    private static let installation = OrukeetInstallation { progress in
        guard !isInstalled else { return }
        try await install(progress: progress)
    }

    public static var isInstalled: Bool { installed(at: directory) }

    static func installed(at directory: URL) -> Bool {
        let stamp = try? String(contentsOf: directory.appendingPathComponent(".revision"), encoding: .utf8)
        return stamp == revision
            && files.allSatisfy { file in
                let values = try? directory.appendingPathComponent(file.path)
                    .resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
                return values?.isRegularFile == true && values?.fileSize == file.bytes
            }
    }

    public static func download(onProgress: (@Sendable (String) -> Void)? = nil) async throws {
        try await ensureInstalled { fraction in
            onProgress?("Preparing Fluid Speech Pro: \(Int(fraction * 100))%")
        }
    }

    @discardableResult
    public static func delete() -> Bool {
        STTRuntime.removeParakeetModelFiles(at: directory)
    }

    static func prepare(progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws -> AsrModels {
        try await ensureInstalled(progress: progress)
        return try load(from: directory)
    }

    private static func ensureInstalled(progress: @escaping @Sendable (Double) -> Void) async throws {
        guard #available(macOS 15.0, *) else { throw StoreError.unsupportedSystem }
        if !isInstalled {
            try await installation.install(progress: progress)
        }
        try Task.checkCancellation()
    }

    static func install(progress: @escaping @Sendable (Double) -> Void) async throws {
        guard
            let base = URL(
                string: "https://huggingface.co/FluidVoice-Labs/fluid-speech-pro-coreml/resolve/\(revision)/")
        else { throw URLError(.badURL) }
        let parent = directory.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        let staging = parent.appendingPathComponent(".install-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: staging) }

        let totalBytes = Double(files.reduce(0) { $0 + $1.bytes })
        var completedBytes = 0
        for file in files {
            let offset = Double(completedBytes)
            let temporary = try await OrukeetModelStore.downloadArchive(
                from: base.appendingPathComponent(file.path), expectedBytes: file.bytes
            ) { fraction in
                // `downloadArchive` reserves the last tenth of its range for unpacking.
                progress((offset + fraction / 0.9 * Double(file.bytes)) / totalBytes * 0.97)
            }
            defer { try? FileManager.default.removeItem(at: temporary) }
            try stage(temporary, as: file, in: staging)
            completedBytes += file.bytes
        }
        try commit(staging, to: directory)
    }

    /// Verifies a downloaded file before it can become part of an installation.
    static func stage(_ temporary: URL, as file: File, in staging: URL) throws {
        guard try temporary.resourceValues(forKeys: [.fileSizeKey]).fileSize == file.bytes,
            try OrukeetModelStore.checksum(of: temporary) == file.sha256
        else { throw CocoaError(.fileReadCorruptFile) }
        let target = staging.appendingPathComponent(file.path)
        try FileManager.default.createDirectory(
            at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: temporary, to: target)
    }

    static func commit(_ staging: URL, to destination: URL) throws {
        try revision.write(
            to: staging.appendingPathComponent(".revision"), atomically: true, encoding: .utf8)
        guard installed(at: staging) else { throw CocoaError(.fileReadCorruptFile) }
        try Task.checkCancellation()
        try OrukeetModelStore.commitInstallation(from: staging, to: destination)
    }

    static func load(from directory: URL) throws -> AsrModels {
        // Same architecture as Ultra, so it shares that version's decode path.
        try OrukeetModelStore.load(from: directory, joint: "JointDecision", version: .ultra)
    }

    static let files = [
        File("Decoder.mlmodelc/analytics/coremldata.bin", 243, "d172cb80cbf3a2cd768952557164db1b50b9c6aef16af3653d2fd7c03d9fe8e5"),
        File("Decoder.mlmodelc/coremldata.bin", 491, "5059c27aa8cc44eb735247d335e18da599d15e30d67b3d2d5633679fc5806f8a"),
        File("Decoder.mlmodelc/metadata.json", 3311, "47ee2ad3514945b6ee3ccd4171ed3b2318e38f3b929e4398ce33b50aca606083"),
        File("Decoder.mlmodelc/model.mil", 11823, "9d605291dfdaef07ef88b8d3dbf0702766f1ceea5649d5d6dee4d2322d8fa678"),
        File("Decoder.mlmodelc/weights/weight.bin", 23604992, "7b3e3a4e3fbb580ae990613915f8ea2309226d85999ae37120912b8352d1df9e"),
        File("Encoder.mlmodelc/analytics/coremldata.bin", 243, "ac53d09c1b1f7f00fd1a07a630d57c4193089b19fe0d3b1571a3ecf91be62aa4"),
        File("Encoder.mlmodelc/coremldata.bin", 427, "abfbc09cc0b8aba7911e38390390f1c5850e3665862238035052e015659ebb74"),
        File("Encoder.mlmodelc/metadata.json", 2758, "cc74be4442be9fe7d6428aa238364d40e91d3c0ca4ce3cfa2f4fef4ad7a42cee"),
        File("Encoder.mlmodelc/model.mil", 621903, "f71d68afe10e227c39d43af07c1aa1a88dd0eb2f63109a3e03711066e38a2e9d"),
        File("Encoder.mlmodelc/weights/weight.bin", 613088448, "4abdc3b4af2ff9b2843105f29677f0e674d2b08638b1ce6feac60876c235c659"),
        File("JointDecision.mlmodelc/analytics/coremldata.bin", 243, "3dd0d66c51f69d683c587d5c88f3256d5e1690105ecf9d8ca4b0c2b8e1c883c7"),
        File("JointDecision.mlmodelc/coremldata.bin", 462, "febdb37a5ad1a119539c33cf68fac1c51f80f40f82c90b6ef312033191ff4063"),
        File("JointDecision.mlmodelc/metadata.json", 2728, "36fa268dd3c132c7305bbe1f17b5891a00f91caf0a883782375c35a97e2f4ada"),
        File("JointDecision.mlmodelc/model.mil", 7178, "618bc532db01d5d80da27d0137e4b50cf2f56dde54e0686a4a1e732d74c1a55c"),
        File("JointDecision.mlmodelc/weights/weight.bin", 12642764, "f0939e8807dded497926a7c3634af698557ec8b155d804f8f40e367e97f90849"),
        File("Preprocessor.mlmodelc/analytics/coremldata.bin", 243, "886396da81b6b29d60d79d903bd5d1f00077a7a4323f40cd2e9214d4205d8e6b"),
        File("Preprocessor.mlmodelc/coremldata.bin", 429, "38f130eac9ffde8c684043d76e3eecdd3b6f9564d9efa59f7a87a34a272a4901"),
        File("Preprocessor.mlmodelc/metadata.json", 2606, "c25d98c19a181b7fa65ee50c34f5066f67172c22f0bf116a42b59443ee4bc37d"),
        File("Preprocessor.mlmodelc/model.mil", 11891, "71d4ad016334b3ad73ea7b69b6813feefe3b81f59e0b5e924f90f088cb02a7c9"),
        File("Preprocessor.mlmodelc/weights/weight.bin", 2150580, "44180071e400951080786feb46452bffc4fb26363a703655ebadb760c8ad4030"),
        File("parakeet_vocab.json", 151122, "7ec60e05f1b24480736ec0eed40900f4626bce1fa9a60fd700ec7e2a59198735"),
    ]
}
