import SwiftUI
import Foundation

/// 设置页：同步状态、AI 与语音能力、应用信息与数据管理。
/// 独立 NavigationStack 承载，适配深色模式、动态字体与安全区。
struct SettingsPage: View {

    private let dependencies: AppDependencies

    @State private var viewModel: SettingsViewModel
    @State private var showClearConfirmation = false

    init(dependencies: AppDependencies) {
        self.dependencies = dependencies
        _viewModel = State(initialValue: SettingsViewModel(dependencies: dependencies))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                DesignTokens.Colors.background.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                        syncSection
                        aiSection
                        aboutSection
                        dataSection
                        privacyNote
                    }
                    .padding(.horizontal, DesignTokens.Layout.pagePadding)
                    .padding(.vertical, DesignTokens.Spacing.md)
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .confirmationDialog(
                "确认清空全部数据？",
                isPresented: $showClearConfirmation,
                titleVisibility: .visible
            ) {
                Button("清空", role: .destructive) {
                    Task { await viewModel.clearAllData() }
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("此操作将删除全部本地备忘录、待办、标签与附件，且不可恢复。")
            }
            .alert(
                "操作失败",
                isPresented: Binding(
                    get: { viewModel.errorMessage != nil },
                    set: { if !$0 { viewModel.clearError() } }
                )
            ) {
                Button("好", role: .cancel) {
                    viewModel.clearError()
                }
            } message: {
                Text(viewModel.errorMessage ?? "未知错误")
            }
            .alert(
                "提示",
                isPresented: Binding(
                    get: { viewModel.infoMessage != nil },
                    set: { if !$0 { viewModel.clearInfo() } }
                )
            ) {
                Button("好", role: .cancel) {
                    viewModel.clearInfo()
                }
            } message: {
                Text(viewModel.infoMessage ?? "")
            }
        }
    }

    // MARK: - 分组内容

    private var syncSection: some View {
        SettingsCard(title: "同步") {
            SyncStatusView(
                status: viewModel.syncStatus,
                backendDescription: viewModel.syncBackendDescription,
                pendingCount: viewModel.pendingChangeCount,
                style: .detailed,
                onSync: {
                    guard viewModel.isSyncEnabled else { return }
                    Task { await viewModel.synchronize() }
                }
            )
            if let lastSyncedAt = viewModel.lastSyncedAt {
                Text("上次同步：\(DateFormatting.relativeString(for: lastSyncedAt))")
                    .font(DesignTokens.Typography.footnote)
                    .foregroundColor(DesignTokens.Colors.textSecondary)
            }
        }
    }

    private var aiSection: some View {
        SettingsCard(title: "AI 与语音") {
            HStack(alignment: .top, spacing: DesignTokens.Spacing.xs) {
                StatusBadge(text: viewModel.aiCapabilityTitle)
                Text(viewModel.aiCapabilityDescription)
                    .font(DesignTokens.Typography.footnote)
                    .foregroundColor(DesignTokens.Colors.textSecondary)
                    .multilineTextAlignment(.leading)
            }
            HStack(alignment: .top, spacing: DesignTokens.Spacing.xs) {
                StatusBadge(text: viewModel.speechCapability.title, systemImage: "mic")
                Text(viewModel.speechCapability.description)
                    .font(DesignTokens.Typography.footnote)
                    .foregroundColor(DesignTokens.Colors.textSecondary)
                    .multilineTextAlignment(.leading)
            }
        }
    }

    private var aboutSection: some View {
        SettingsCard(title: "关于") {
            infoRow(label: "应用名称", value: viewModel.appName)
            infoRow(label: "版本", value: viewModel.fullVersion)
            infoRow(label: "Bundle ID", value: viewModel.bundleIdentifier)
            infoRow(label: "最低系统", value: BuildConfiguration.minimumIOSVersion)
        }
    }

    private var dataSection: some View {
        SettingsCard(title: "数据管理") {
            Button(role: .destructive) {
                showClearConfirmation = true
            } label: {
                HStack(spacing: DesignTokens.Spacing.xs) {
                    if viewModel.isClearing {
                        ProgressView()
                    }
                    Text("清空全部数据")
                }
                .frame(maxWidth: .infinity)
                .frame(minHeight: DesignTokens.Layout.minimumTapSize)
            }
            .buttonStyle(.borderedProminent)
            .disabled(viewModel.isClearing)
        }
    }

    private var privacyNote: some View {
        Text("所有备忘录默认保存在本机；未签名或未登录 iCloud 时自动使用本地同步。")
            .font(DesignTokens.Typography.footnote)
            .foregroundColor(DesignTokens.Colors.textTertiary)
            .multilineTextAlignment(.leading)
            .padding(.horizontal, DesignTokens.Spacing.xs)
    }

    private func infoRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(DesignTokens.Typography.subheadline)
                .foregroundColor(DesignTokens.Colors.textSecondary)
            Spacer()
            Text(value)
                .font(DesignTokens.Typography.subheadline)
                .foregroundColor(DesignTokens.Colors.textPrimary)
                .multilineTextAlignment(.trailing)
        }
    }
}

/// 设置页内分组卡片：surface 底色、large 圆角。
private struct SettingsCard<Content: View>: View {

    let title: String

    @ViewBuilder
    let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            Text(title)
                .font(DesignTokens.Typography.headline)
                .foregroundColor(DesignTokens.Colors.textPrimary)
            content()
        }
        .padding(DesignTokens.Spacing.md)
        .background(DesignTokens.Colors.surface, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.large))
    }
}
