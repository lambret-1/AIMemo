import SwiftUI
import Foundation

/// 独立全屏备忘录编辑页：标题、正文、AI 能力提示、智能整理与保存。
/// 由列表或详情通过 fullScreenCover 呈现，自带独立 NavigationStack 与边缘返回手势。
struct MemoEditorPage: View {
    private let dependencies: AppDependencies
    private let memoID: UUID?
    private let onSaved: (UUID) -> Void

    @State private var model: MemoEditorViewModel
    @State private var isShowingVoiceRecorder = false
    @Environment(\.dismiss) private var dismiss

    init(dependencies: AppDependencies,
         memoID: UUID?,
         onSaved: @escaping (UUID) -> Void) {
        self.dependencies = dependencies
        self.memoID = memoID
        self.onSaved = onSaved
        _model = State(initialValue: MemoEditorViewModel(
            repository: dependencies.repository,
            organizeService: dependencies.organizeService,
            memoID: memoID
        ))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                DesignTokens.Colors.background.ignoresSafeArea()
                if model.isLoading {
                    LoadingStateView(message: "正在加载备忘录…")
                } else {
                    editorContent
                }
            }
            .navigationTitle(model.isNew ? "新建备忘录" : "编辑备忘录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        HStack(spacing: DesignTokens.Spacing.xxs) {
                            Image(systemName: "chevron.left")
                            Text("返回")
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    saveButton
                }
            }
            .edgeSwipeBack {
                dismiss()
            }
            .task {
                model.loadIfNeeded()
            }
            .alert("无法完成操作",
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
            .fullScreenCover(isPresented: $isShowingVoiceRecorder) {
                VoiceRecordingView(speechService: dependencies.speechService) { text in
                    if model.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        model.content = text
                    } else {
                        model.content += "\n" + text
                    }
                }
            }
        }
    }

    private var editorContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                titleField
                contentField
                capabilityRow
                organizeButton
                voiceRecorderButton
                if let hint = model.organizeHint {
                    StatusBadge(text: hint, tint: DesignTokens.Colors.success)
                }
            }
            .padding(.horizontal, DesignTokens.Layout.pagePadding)
            .padding(.vertical, DesignTokens.Spacing.md)
        }
    }

    private var titleField: some View {
        TextField("标题（可选）", text: $model.title)
            .font(DesignTokens.Typography.title)
            .foregroundColor(DesignTokens.Colors.textPrimary)
            .padding(DesignTokens.Spacing.sm)
            .background(DesignTokens.Colors.surface, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.medium))
    }

    private var contentField: some View {
        ZStack(alignment: .topLeading) {
            if model.content.isEmpty {
                Text("记录你的想法…")
                    .font(DesignTokens.Typography.body)
                    .foregroundColor(DesignTokens.Colors.textTertiary)
                    .padding(DesignTokens.Spacing.sm)
            }
            TextEditor(text: $model.content)
                .font(DesignTokens.Typography.body)
                .foregroundColor(DesignTokens.Colors.textPrimary)
                .scrollContentBackground(.hidden)
                .frame(minHeight: DesignTokens.Layout.editorMinHeight)
                .padding(DesignTokens.Spacing.xxs)
        }
        .background(DesignTokens.Colors.surface, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.medium))
    }

    private var capabilityRow: some View {
        HStack(alignment: .top, spacing: DesignTokens.Spacing.xs) {
            StatusBadge(text: dependencies.aiCapability.title)
            Text(dependencies.aiCapabilityDescription)
                .font(DesignTokens.Typography.footnote)
                .foregroundColor(DesignTokens.Colors.textSecondary)
                .multilineTextAlignment(.leading)
        }
    }

    private var organizeButton: some View {
        Button {
            Task { await model.organize() }
        } label: {
            HStack(spacing: DesignTokens.Spacing.xs) {
                if model.isOrganizing {
                    ProgressView()
                } else {
                    Image(systemName: "sparkles")
                }
                Text("智能整理")
            }
            .frame(minHeight: DesignTokens.Layout.minimumTapSize)
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(model.isOrganizing)
    }

    private var voiceRecorderButton: some View {
        Button {
            isShowingVoiceRecorder = true
        } label: {
            HStack(spacing: DesignTokens.Spacing.xs) {
                Image(systemName: "mic.fill")
                Text("语音录入")
            }
            .frame(minHeight: DesignTokens.Layout.minimumTapSize)
        }
        .buttonStyle(.bordered)
    }

    private var saveButton: some View {
        Button {
            Task {
                if let id = await model.save() {
                    onSaved(id)
                    dismiss()
                }
            }
        } label: {
            if model.isSaving {
                ProgressView()
            } else {
                Text("保存")
            }
        }
        .disabled(!model.canSave || model.isSaving)
    }
}
