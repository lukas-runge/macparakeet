import XCTest

@testable import MacParakeetCore

final class FluidSpeechProModelStoreTests: XCTestCase {
    private func temporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    func testIncompleteDownloadIsNeitherInstalledNorCommitted() throws {
        let root = try temporaryDirectory()
        let staging = root.appendingPathComponent("staging")
        let destination = root.appendingPathComponent("installed")
        for directory in [staging, destination] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        let marker = destination.appendingPathComponent("previous")
        try Data("previous".utf8).write(to: marker)

        XCTAssertThrowsError(try FluidSpeechProModelStore.commit(staging, to: destination))
        XCTAssertFalse(FluidSpeechProModelStore.installed(at: staging))
        XCTAssertEqual(try Data(contentsOf: marker), Data("previous".utf8))
    }

    func testStageRejectsFileWithWrongChecksum() throws {
        let root = try temporaryDirectory()
        let staging = root.appendingPathComponent("staging")
        let download = root.appendingPathComponent("download")
        try Data("abc".utf8).write(to: download)

        let wrong = FluidSpeechProModelStore.File("a/b", 3, String(repeating: "0", count: 64))
        XCTAssertThrowsError(try FluidSpeechProModelStore.stage(download, as: wrong, in: staging))

        let right = FluidSpeechProModelStore.File(
            "a/b", 3, "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        try FluidSpeechProModelStore.stage(download, as: right, in: staging)
        XCTAssertEqual(try Data(contentsOf: staging.appendingPathComponent("a/b")), Data("abc".utf8))
    }

    func testVariantHasOwnIdentityAndKeepsUltraCapabilities() {
        XCTAssertNil(ParakeetModelVariant.fluidSpeechPro.asrModelVersion)
        XCTAssertFalse(ParakeetModelVariant.fluidSpeechPro.isEnglishOnly)
        XCTAssertFalse(ParakeetModelVariant.fluidSpeechPro.usesUnifiedEngine)
        let capabilities = SpeechEngineCapabilityRegistry.capabilities(for: .parakeet(.fluidSpeechPro))
        XCTAssertTrue(capabilities.supportsTailPreview)
        XCTAssertTrue(capabilities.supportsCustomVocabulary)
        XCTAssertEqual(capabilities.telemetryIdentity.engineVariant, .fixed("fluid-speech-pro"))
        XCTAssertEqual(SpeechEnginePreference.defaultParakeetModelVariant, .v3)
    }

    /// Opt in with a folder of 16 kHz WAV files. Downloads the real model into the isolated test cache.
    func testRealInstallationTranscribesAndPreviews() async throws {
        guard let path = ProcessInfo.processInfo.environment["FLUID_SPEECH_PRO_AUDIO_DIR"] else {
            throw XCTSkip("Set FLUID_SPEECH_PRO_AUDIO_DIR to run the real Core ML test")
        }
        let defaults = try XCTUnwrap(UserDefaults(suiteName: makeIsolatedDefaultsSuite("FluidSpeechPro-")))
        let runtime = STTRuntime(parakeetModelVariant: .fluidSpeechPro, defaults: defaults)
        let files = try FileManager.default.contentsOfDirectory(
            at: URL(fileURLWithPath: path), includingPropertiesForKeys: nil
        ).filter { $0.pathExtension == "wav" }
        XCTAssertFalse(files.isEmpty)
        for file in files {
            for job: STTJobKind in [.dictation, .fileTranscription] {
                let result = try await runtime.transcribe(audioPath: file.path, job: job, onProgress: nil)
                XCTAssertEqual(result.engineVariant, "fluid-speech-pro")
                XCTAssertFalse(result.text.isEmpty)
                XCTAssertFalse(result.words.isEmpty)
                print("FLUID \(job) \(result.text)")
            }
            let samples = STTRuntime.paddedDictationSamples(audioPath: file.path)
            let preview = try await runtime.transcribeDictationPreview(
                samples: samples, speechEngine: SpeechEngineSelection(engine: .parakeet))
            XCTAssertFalse(preview.text.isEmpty)
            print("FLUID preview \(preview.text)")
        }
        await runtime.shutdown()
        XCTAssertTrue(FluidSpeechProModelStore.isInstalled)
    }

    /// Opt in with a WAV file and the term its transcript should contain after boosting.
    func testRealCustomVocabularyBoosting() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let path = environment["FLUID_SPEECH_PRO_VOCABULARY_AUDIO"],
            let term = environment["FLUID_SPEECH_PRO_VOCABULARY_TERM"]
        else {
            throw XCTSkip("Set FLUID_SPEECH_PRO_VOCABULARY_AUDIO and _TERM to run the real boosting test")
        }
        let defaults = try XCTUnwrap(UserDefaults(suiteName: makeIsolatedDefaultsSuite("FluidSpeechProVocabulary-")))
        let runtime = STTRuntime(
            parakeetModelVariant: .fluidSpeechPro, defaults: defaults,
            customVocabularyProvider: FixedVocabulary(term: term),
            customVocabularyRescorer: FluidAudioCustomVocabularyRescorer(),
            customVocabularyRecognitionBoostingEnabled: { true })
        let result = try await runtime.transcribe(audioPath: path, job: .fileTranscription, onProgress: nil)
        print("FLUID vocabulary \(result.text)")
        XCTAssertTrue(result.text.contains(term), result.text)
        await runtime.shutdown()
    }
}

private struct FixedVocabulary: CustomVocabularyBoostingTermProviding {
    let term: String

    func currentVocabulary() async -> CustomVocabularyBoostingVocabulary {
        CustomVocabularyBoostingVocabulary(terms: [term])
    }
}
