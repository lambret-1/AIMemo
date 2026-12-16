import SwiftUI
import AVFoundation
import Observation

/// 语音录音与转写模型：负责麦克风权限、会话配置、录音、计时、端侧转写与临时文件清理。
@Observable
@MainActor
final class VoiceRecorderModel {
    let speechService: SpeechTranscriptionService

    var isRecording: Bool
    var isTranscribing: Bool
    var recordedDuration: TimeInterval
    var transcript: String
    var errorMessage: String?

    private var recorder: AVAudioRecorder?
    private var audioFileURL: URL?
    private var timerTask: Task<Void, Never>?

    init(speechService: SpeechTranscriptionService) {
        self.speechService = speechService
        self.isRecording = false
        self.isTranscribing = false
        self.recordedDuration = 0
        self.transcript = ""
        self.errorMessage = nil
    }

    var capability: SpeechTranscriptionCapability {
        speechService.capability
    }

    /// 录音中停止并转写，空闲时开始录音；转写过程中忽略触发。
    func toggleRecording() async {
        guard !isTranscribing else { return }
        if isRecording {
            await stopRecording()
        } else {
            await startRecording()
        }
    }

    /// 请求麦克风权限并开始录制 AAC/m4a 到临时目录。
    func startRecording() async {
        guard capability.isAvailable else {
            errorMessage = capability.description
            return
        }
        guard !isRecording else { return }

        let granted = await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
        guard granted else {
            errorMessage = "未获得麦克风权限，请在系统设置中允许访问麦克风"
            return
        }

        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .default)
            try session.setActive(true)
        } catch {
            errorMessage = "无法激活录音会话：\(error.localizedDescription)"
            return
        }

        let fileURL = makeRecordingURL()
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 44100.0,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]

        let recorder: AVAudioRecorder
        do {
            recorder = try AVAudioRecorder(url: fileURL, settings: settings)
        } catch {
            removeFile(at: fileURL)
            deactivateSession()
            errorMessage = "录音器创建失败：\(error.localizedDescription)"
            return
        }
        recorder.prepareToRecord()
        guard recorder.record() else {
            removeFile(at: fileURL)
            deactivateSession()
            errorMessage = "录音未能启动，请稍后重试"
            return
        }

        self.recorder = recorder
        self.audioFileURL = fileURL
        self.isRecording = true
        self.recordedDuration = 0
        self.transcript = ""
        self.errorMessage = nil
        startTimer()
    }

    /// 停止录音、取消计时并调用端侧转写；完成后清理临时文件。
    func stopRecording() async {
        guard isRecording else { return }
        recorder?.stop()
        recorder = nil
        cancelTimer()
        deactivateSession()

        isRecording = false
        isTranscribing = true
        defer { isTranscribing = false }

        guard let fileURL = audioFileURL else {
            errorMessage = "录音文件不存在"
            audioFileURL = nil
            return
        }
        do {
            let text = try await speechService.transcribe(audioFileURL: fileURL, localeIdentifier: "zh-CN")
            transcript = text
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
        removeFile(at: fileURL)
        audioFileURL = nil
    }

    /// 取消计时任务、停止录音、停用会话并删除临时文件，复位全部状态。
    func cleanup() {
        cancelTimer()
        recorder?.stop()
        recorder = nil
        deactivateSession()
        if let fileURL = audioFileURL {
            removeFile(at: fileURL)
            audioFileURL = nil
        }
        isRecording = false
        isTranscribing = false
        recordedDuration = 0
        transcript = ""
    }

    func clearError() {
        errorMessage = nil
    }

    // MARK: - 私有辅助

    private func startTimer() {
        cancelTimer()
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    try await Task.sleep(nanoseconds: 200_000_000)
                } catch {
                    break
                }
                guard let self else { return }
                self.recordedDuration += 0.2
            }
        }
    }

    private func cancelTimer() {
        timerTask?.cancel()
        timerTask = nil
    }

    private func makeRecordingURL() -> URL {
        let filename = "aimemo-recording-\(UUID().uuidString).m4a"
        return FileManager.default.temporaryDirectory.appendingPathComponent(filename)
    }

    private func deactivateSession() {
        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            if errorMessage == nil {
                errorMessage = "录音会话停用失败：\(error.localizedDescription)"
            }
        }
    }

    private func removeFile(at url: URL) {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            AppLog.error(error, context: "清理录音临时文件失败")
        }
    }
}

/// 语音录入全屏页面：独立导航、录音控制、转写进度与结果回填。
struct VoiceRecordingView: View {
    private let speechService: SpeechTranscriptionService
    private let onTranscription: (String) -> Void

    @State private var model: VoiceRecorderModel
    @Environment(\.dismiss) private var dismiss

    init(speechService: SpeechTranscriptionService,
         onTranscription: @escaping (String) -> Void) {
        self.speechService = speechService
        self.onTranscription = onTranscription
        _model = State(initialValue: VoiceRecorderModel(speechService: speechService))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                DesignTokens.Colors.background.ignoresSafeArea()
                content
            }
            .navigationTitle("语音录入")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        model.cleanup()
                        dismiss()
                    } label: {
                        HStack(spacing: DesignTokens.Spacing.xxs) {
                            Image(systemName: "chevron.left")
                            Text("返回")
                        }
                    }
                }
            }
            .edgeSwipeBack {
                model.cleanup()
                dismiss()
            }
            .onDisappear {
                model.cleanup()
            }
            .alert("语音录入失败",
                   isPresented: Binding(
                    get: { model.errorMessage != nil },
                    set: { presented in
                        if !presented {
                            model.clearError()
                        }
                    }
                   )) {
                Button("好", role: .cancel) {
                    model.clearError()
                }
            } message: {
                Text(model.errorMessage ?? "未知错误")
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                capabilityRow
                if !model.capability.isAvailable {
                    ErrorStateView(
                        title: "语音转写不可用",
                        message: model.capability.description,
                        retryTitle: "知道了",
                        retry: nil
                    )
                } else {
                    recorderPanel
                }
            }
            .padding(.horizontal, DesignTokens.Layout.pagePadding)
            .padding(.vertical, DesignTokens.Spacing.md)
        }
    }

    private var capabilityRow: some View {
        HStack(alignment: .top, spacing: DesignTokens.Spacing.xs) {
            StatusBadge(text: model.capability.title, systemImage: "mic")
            Text(model.capability.description)
                .font(DesignTokens.Typography.footnote)
                .foregroundColor(DesignTokens.Colors.textSecondary)
                .multilineTextAlignment(.leading)
        }
    }

    private var recorderPanel: some View {
        VStack(spacing: DesignTokens.Spacing.md) {
            Button {
                Task { await model.toggleRecording() }
            } label: {
                Image(systemName: model.isRecording ? "stop.fill" : "mic.fill")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 72, height: 72)
                    .background(
                        model.isRecording ? DesignTokens.Colors.danger : DesignTokens.Colors.accent,
                        in: Circle()
                    )
            }
            .buttonStyle(CardPressStyle())
            .disabled(model.isTranscribing)
            .accessibilityLabel(model.isRecording ? "停止录音" : "开始录音")

            Text(String(format: "%.1f 秒", model.recordedDuration))
                .font(DesignTokens.Typography.headline)
                .foregroundColor(DesignTokens.Colors.textPrimary)

            if model.isTranscribing {
                HStack(spacing: DesignTokens.Spacing.xs) {
                    ProgressView()
                    Text("正在转写…")
                        .font(DesignTokens.Typography.subheadline)
                        .foregroundColor(DesignTokens.Colors.textSecondary)
                }
            }

            if !model.transcript.isEmpty {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                    Text(model.transcript)
                        .font(DesignTokens.Typography.body)
                        .foregroundColor(DesignTokens.Colors.textPrimary)
                        .textSelection(.enabled)
                    Button {
                        onTranscription(model.transcript)
                        model.cleanup()
                        dismiss()
                    } label: {
                        HStack(spacing: DesignTokens.Spacing.xs) {
                            Image(systemName: "text.insert")
                            Text("填入正文")
                        }
                        .frame(minHeight: DesignTokens.Layout.minimumTapSize)
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    Button {
                        model.cleanup()
                    } label: {
                        Text("重新录音")
                            .frame(minHeight: DesignTokens.Layout.minimumTapSize)
                    }
                    .buttonStyle(.bordered)
                }
                .padding(DesignTokens.Spacing.md)
                .background(DesignTokens.Colors.surface, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.large))
            }
        }
        .frame(maxWidth: .infinity)
    }
}
