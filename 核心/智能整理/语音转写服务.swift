import Foundation
import Speech
import AVFoundation
import Observation

/// 端侧语音转写能力档位。
enum SpeechTranscriptionCapability: Equatable, Sendable {
    case speechAnalyzer
    case sfSpeechRecognizer
    case unavailable(String)

    var isAvailable: Bool {
        switch self {
        case .speechAnalyzer, .sfSpeechRecognizer:
            return true
        case .unavailable:
            return false
        }
    }

    var title: String {
        switch self {
        case .speechAnalyzer:
            return "SpeechAnalyzer"
        case .sfSpeechRecognizer:
            return "系统语音识别"
        case .unavailable:
            return "语音转写不可用"
        }
    }

    var description: String {
        switch self {
        case .speechAnalyzer:
            return "使用 iOS 26 SpeechAnalyzer 在端侧完成语音转写"
        case .sfSpeechRecognizer:
            return "使用系统语音识别在端侧完成语音转写"
        case .unavailable(let reason):
            return reason
        }
    }
}

/// 语音转写错误类型，均携带可读中文描述。
enum SpeechTranscriptionError: Error, LocalizedError, Equatable, Sendable {
    case emptyAudio
    case unavailable(String)
    case permissionDenied
    case transcriptionFailed(String)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .emptyAudio:
            return "音频文件为空或不存在"
        case .unavailable(let message):
            return message
        case .permissionDenied:
            return "语音识别权限被拒绝"
        case .transcriptionFailed(let message):
            return message
        case .cancelled:
            return "语音转写已取消"
        }
    }
}

/// 语音转写服务协议。
@MainActor
protocol SpeechTranscriptionServiceProtocol: AnyObject {
    var capability: SpeechTranscriptionCapability { get }
    func requestAuthorization() async -> Bool
    func transcribe(audioFileURL: URL, localeIdentifier: String) async throws -> String
}

/// 端侧语音转写服务：优先 iOS 26 SpeechAnalyzer，降级 SFSpeechRecognizer 端侧识别；
/// 不请求网络，不使用第三方依赖。
/// 识别任务的线程安全协调器：保证 continuation 仅恢复一次，并把协程取消传导到底层识别任务。
private final class SpeechRecognitionGate: @unchecked Sendable {

    private let lock = NSLock()
    private var continuation: CheckedContinuation<String, Error>?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var isCancelled = false
    private var isFinished = false

    func attach(_ continuation: CheckedContinuation<String, Error>) {
        lock.lock()
        if isFinished {
            lock.unlock()
            continuation.resume(throwing: CancellationError())
            return
        }
        self.continuation = continuation
        let cancelledBeforeAttach = isCancelled
        lock.unlock()
        if cancelledBeforeAttach {
            cancel()
        }
    }

    func setTask(_ task: SFSpeechRecognitionTask) {
        lock.lock()
        let shouldCancel = isCancelled || isFinished
        if !shouldCancel {
            recognitionTask = task
        }
        lock.unlock()
        if shouldCancel {
            task.cancel()
        }
    }

    func cancel() {
        lock.lock()
        isCancelled = true
        let pendingTask = recognitionTask
        lock.unlock()
        pendingTask?.cancel()
        finish(with: .failure(CancellationError()))
    }

    func handle(result: SFSpeechRecognitionResult?, error: Error?) {
        if let error = error {
            let nsError = error as NSError
            if nsError.domain == "kLSRErrorDomain" && nsError.code == 301 {
                finish(with: .failure(CancellationError()))
            } else {
                finish(with: .failure(
                    SpeechTranscriptionError.transcriptionFailed(error.localizedDescription)
                ))
            }
            return
        }
        guard let result = result else {
            finish(with: .failure(
                SpeechTranscriptionError.transcriptionFailed("未识别到语音内容")
            ))
            return
        }
        finish(with: .success(result.bestTranscription.formattedString))
    }

    private func finish(with result: Result<String, Error>) {
        lock.lock()
        guard !isFinished else {
            lock.unlock()
            return
        }
        isFinished = true
        let pendingContinuation = continuation
        continuation = nil
        let pendingTask = recognitionTask
        recognitionTask = nil
        lock.unlock()

        if case .failure = result {
            pendingTask?.cancel()
        }
        pendingContinuation?.resume(with: result)
    }
}

@Observable
@MainActor
final class SpeechTranscriptionService: SpeechTranscriptionServiceProtocol {

    private(set) var capability: SpeechTranscriptionCapability
    private(set) var isTranscribing: Bool
    private(set) var lastError: String?

    private let localeIdentifier: String

    init(localeIdentifier: String = "zh-CN") {
        self.localeIdentifier = localeIdentifier
        self.isTranscribing = false
        self.lastError = nil
        self.capability = Self.resolveCapability(localeIdentifier: localeIdentifier)
    }

    // MARK: - 权限

    func requestAuthorization() async -> Bool {
        guard capability.isAvailable else {
            return false
        }

        let status = SFSpeechRecognizer.authorizationStatus()
        switch status {
        case .authorized:
            return true
        case .denied, .restricted:
            return false
        case .notDetermined:
            return await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { authorizationStatus in
                    continuation.resume(returning: authorizationStatus == .authorized)
                }
            }
        @unknown default:
            return false
        }
    }

    // MARK: - 转写

    func transcribe(audioFileURL: URL, localeIdentifier: String) async throws -> String {
        guard capability.isAvailable else {
            let failure = SpeechTranscriptionError.unavailable(capability.description)
            lastError = failure.errorDescription
            throw failure
        }

        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: audioFileURL.path) else {
            let failure = SpeechTranscriptionError.emptyAudio
            lastError = failure.errorDescription
            throw failure
        }

        let fileSize: UInt64
        do {
            let attributes = try fileManager.attributesOfItem(atPath: audioFileURL.path)
            guard let sizeNumber = attributes[.size] as? NSNumber else {
                throw SpeechTranscriptionError.emptyAudio
            }
            fileSize = sizeNumber.uint64Value
        } catch {
            let failure = SpeechTranscriptionError.emptyAudio
            lastError = failure.errorDescription
            throw failure
        }
        guard fileSize > 0 else {
            let failure = SpeechTranscriptionError.emptyAudio
            lastError = failure.errorDescription
            throw failure
        }

        isTranscribing = true
        defer {
            isTranscribing = false
        }

        do {
            let result: String
            #if compiler(>=6.2)
            if #available(iOS 26.0, *) {
                if capability == .speechAnalyzer {
                    result = try await transcribeWithSpeechAnalyzer(
                        audioFileURL: audioFileURL,
                        localeIdentifier: localeIdentifier
                    )
                } else {
                    result = try await transcribeWithSFSpeechRecognizer(
                        audioFileURL: audioFileURL,
                        localeIdentifier: localeIdentifier
                    )
                }
            } else {
                result = try await transcribeWithSFSpeechRecognizer(
                    audioFileURL: audioFileURL,
                    localeIdentifier: localeIdentifier
                )
            }
            #else
            result = try await transcribeWithSFSpeechRecognizer(
                audioFileURL: audioFileURL,
                localeIdentifier: localeIdentifier
            )
            #endif

            let trimmed = result.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                let failure = SpeechTranscriptionError.transcriptionFailed("未识别到语音内容")
                lastError = failure.errorDescription
                throw failure
            }
            lastError = nil
            return trimmed
        } catch let failure as SpeechTranscriptionError {
            lastError = failure.errorDescription
            throw failure
        } catch is CancellationError {
            let failure = SpeechTranscriptionError.cancelled
            lastError = failure.errorDescription
            throw failure
        } catch {
            let failure = SpeechTranscriptionError.transcriptionFailed(error.localizedDescription)
            lastError = failure.errorDescription
            throw failure
        }
    }

    // MARK: - 能力判断

    private static func resolveCapability(localeIdentifier: String) -> SpeechTranscriptionCapability {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            return .speechAnalyzer
        }
        #endif

        let locale = Locale(identifier: localeIdentifier)
        guard let recognizer = SFSpeechRecognizer(locale: locale),
              recognizer.supportsOnDeviceRecognition else {
            return .unavailable("当前设备不支持端侧语音识别")
        }
        return .sfSpeechRecognizer
    }

    // MARK: - SFSpeechRecognizer 端侧识别

    private func transcribeWithSFSpeechRecognizer(
        audioFileURL: URL,
        localeIdentifier: String
    ) async throws -> String {
        let locale = Locale(identifier: localeIdentifier)
        guard let recognizer = SFSpeechRecognizer(locale: locale) else {
            throw SpeechTranscriptionError.unavailable("当前设备不支持该语言的端侧语音识别")
        }
        guard recognizer.supportsOnDeviceRecognition else {
            throw SpeechTranscriptionError.unavailable("当前设备不支持端侧语音识别")
        }

        let request = SFSpeechURLRecognitionRequest(url: audioFileURL)
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = false

        let gate = SpeechRecognitionGate()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                gate.attach(continuation)
                let recognitionTask = recognizer.recognitionTask(with: request) { result, error in
                    gate.handle(result: result, error: error)
                }
                gate.setTask(recognitionTask)
            }
        } onCancel: {
            gate.cancel()
        }
    }

    // MARK: - SpeechAnalyzer 端侧识别（仅 Swift 6.2 + iOS 26+ 编译进入）

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    private func transcribeWithSpeechAnalyzer(
        audioFileURL: URL,
        localeIdentifier: String
    ) async throws -> String {
        let locale = Locale(identifier: localeIdentifier)
        guard let supportedLocale = SpeechTranscriber.supportedLocale(equivalentTo: locale) else {
            throw SpeechTranscriptionError.unavailable("当前设备不支持该语言的端侧语音识别")
        }

        let transcriber = SpeechTranscriber(locale: supportedLocale, preset: .offlineTranscription)

        let audioFile: AVAudioFile
        do {
            audioFile = try AVAudioFile(forReading: audioFileURL)
        } catch {
            throw SpeechTranscriptionError.transcriptionFailed(
                "音频文件无法读取：\(error.localizedDescription)"
            )
        }

        let analyzer = SpeechAnalyzer(
            inputAudioFile: audioFile,
            modules: [transcriber],
            finishAfterFile: true
        )

        var parts: [String] = []
        for try await result in transcriber.results {
            let text = String(result.text.characters)
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                parts.append(trimmed)
            }
        }
        _ = analyzer
        return parts.joined(separator: " ")
    }
    #endif
}
