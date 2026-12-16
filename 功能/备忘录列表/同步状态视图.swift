import SwiftUI

/// 同步状态视图的两种形态：紧凑态用于工具栏，详细态用于设置页卡片。
enum SyncStatusViewStyle {
    case compact
    case detailed
}

/// 只读展示同步状态，并通过 `onSync` 触发外部同步；不直接持有同步服务。
struct SyncStatusView: View {
    private let status: SyncStatus
    private let backendDescription: String
    private let pendingCount: Int
    private let style: SyncStatusViewStyle
    private let onSync: (() -> Void)?

    init(status: SyncStatus,
         backendDescription: String = "",
         pendingCount: Int = 0,
         style: SyncStatusViewStyle = .compact,
         onSync: (() -> Void)? = nil) {
        self.status = status
        self.backendDescription = backendDescription
        self.pendingCount = pendingCount
        self.style = style
        self.onSync = onSync
    }

    private var tint: Color {
        switch status {
        case .idle:
            return DesignTokens.Colors.textSecondary
        case .syncing:
            return DesignTokens.Colors.accent
        case .synced:
            return DesignTokens.Colors.success
        case .failed:
            return DesignTokens.Colors.danger
        }
    }

    private var isSyncing: Bool {
        status == .syncing
    }

    var body: some View {
        switch style {
        case .compact:
            compactBody
        case .detailed:
            detailedBody
        }
    }

    // MARK: - 紧凑态

    @ViewBuilder
    private var compactBody: some View {
        if let onSync {
            Button {
                onSync()
            } label: {
                compactContent
            }
            .buttonStyle(CardPressStyle())
            .disabled(isSyncing)
            .frame(minWidth: DesignTokens.Layout.minimumTapSize,
                   minHeight: DesignTokens.Layout.minimumTapSize)
            .accessibilityLabel("同步备忘录")
        } else {
            compactContent
        }
    }

    private var compactContent: some View {
        HStack(spacing: DesignTokens.Spacing.xs) {
            StatusBadge(text: status.title, systemImage: status.systemImageName, tint: tint)
            if isSyncing {
                ProgressView()
            } else if onSync != nil {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .foregroundColor(DesignTokens.Colors.textSecondary)
            }
        }
    }

    // MARK: - 详细态

    private var detailedBody: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            HStack(spacing: DesignTokens.Spacing.xs) {
                StatusBadge(text: status.title, systemImage: status.systemImageName, tint: tint)
                if isSyncing {
                    ProgressView()
                }
                Spacer()
            }
            if !backendDescription.isEmpty {
                Text(backendDescription)
                    .font(DesignTokens.Typography.footnote)
                    .foregroundColor(DesignTokens.Colors.textSecondary)
            }
            if pendingCount > 0 {
                Text("待同步 \(pendingCount) 项")
                    .font(DesignTokens.Typography.footnote)
                    .foregroundColor(DesignTokens.Colors.textSecondary)
            }
            if let onSync {
                Button {
                    onSync()
                } label: {
                    HStack(spacing: DesignTokens.Spacing.xs) {
                        if isSyncing {
                            ProgressView()
                        } else {
                            Image(systemName: "arrow.triangle.2.circlepath")
                        }
                        Text("立即同步")
                    }
                    .frame(minHeight: DesignTokens.Layout.minimumTapSize)
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(isSyncing)
            }
        }
        .padding(DesignTokens.Spacing.md)
        .background(DesignTokens.Colors.surface, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.large))
    }
}
