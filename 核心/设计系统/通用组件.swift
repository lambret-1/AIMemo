import SwiftUI

/// 状态徽章：低透明度胶囊底色 + 可选图标 + 文字。
struct StatusBadge: View {
    let text: String
    let systemImage: String?
    let tint: Color

    init(text: String,
         systemImage: String? = nil,
         tint: Color = DesignTokens.Colors.accent) {
        self.text = text
        self.systemImage = systemImage
        self.tint = tint
    }

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.xxs) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(DesignTokens.Typography.caption)
            }
            Text(text)
                .font(DesignTokens.Typography.caption)
        }
        .foregroundColor(tint)
        .padding(.horizontal, DesignTokens.Spacing.xs)
        .padding(.vertical, DesignTokens.Spacing.xxs)
        .background(tint.opacity(0.12))
        .clipShape(Capsule())
    }
}

/// 加载态：进度指示器 + 文案，垂直居中。
struct LoadingStateView: View {
    let message: String

    init(message: String = "正在加载…") {
        self.message = message
    }

    var body: some View {
        VStack(spacing: DesignTokens.Spacing.md) {
            ProgressView()
                .controlSize(.large)
            Text(message)
                .font(DesignTokens.Typography.subheadline)
                .foregroundColor(DesignTokens.Colors.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(DesignTokens.Spacing.lg)
        .accessibilityElement(children: .combine)
    }
}

/// 空态：图标 + 标题 + 说明 + 可选主按钮。
struct EmptyStateView: View {
    let title: String
    let message: String
    let systemImage: String
    let actionTitle: String?
    let action: (() -> Void)?

    init(title: String,
         message: String,
         systemImage: String,
         actionTitle: String? = nil,
         action: (() -> Void)? = nil) {
        self.title = title
        self.message = message
        self.systemImage = systemImage
        self.actionTitle = actionTitle
        self.action = action
    }

    var body: some View {
        VStack(spacing: DesignTokens.Spacing.md) {
            Image(systemName: systemImage)
                .font(.system(size: 56, weight: .light))
                .foregroundColor(DesignTokens.Colors.textTertiary)
            Text(title)
                .font(DesignTokens.Typography.headline)
                .foregroundColor(DesignTokens.Colors.textPrimary)
            Text(message)
                .font(DesignTokens.Typography.subheadline)
                .foregroundColor(DesignTokens.Colors.textSecondary)
                .multilineTextAlignment(.center)

            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.top, DesignTokens.Spacing.sm)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(DesignTokens.Spacing.lg)
    }
}

/// 错误态：警示图标 + 标题 + 错误说明 + 可选重试按钮。
struct ErrorStateView: View {
    let title: String
    let message: String
    let retryTitle: String
    let retry: (() -> Void)?

    init(title: String = "加载失败",
         message: String,
         retryTitle: String = "重试",
         retry: (() -> Void)? = nil) {
        self.title = title
        self.message = message
        self.retryTitle = retryTitle
        self.retry = retry
    }

    var body: some View {
        VStack(spacing: DesignTokens.Spacing.md) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 56, weight: .light))
                .foregroundColor(DesignTokens.Colors.danger)
            Text(title)
                .font(DesignTokens.Typography.headline)
                .foregroundColor(DesignTokens.Colors.textPrimary)
            Text(message)
                .font(DesignTokens.Typography.subheadline)
                .foregroundColor(DesignTokens.Colors.textSecondary)
                .multilineTextAlignment(.center)

            if let retry {
                Button(action: retry) {
                    Text(retryTitle)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.top, DesignTokens.Spacing.sm)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(DesignTokens.Spacing.lg)
    }
}

/// 标签胶囊：使用标签颜色的低透明度背景与前景色。
struct TagChip: View {
    let name: String
    let colorHex: String

    init(name: String, colorHex: String) {
        self.name = name
        self.colorHex = colorHex
    }

    private var tagColor: Color {
        Color(hex: colorHex)
    }

    var body: some View {
        Text(name)
            .font(DesignTokens.Typography.caption)
            .foregroundColor(tagColor)
            .padding(.horizontal, DesignTokens.Spacing.xs)
            .padding(.vertical, DesignTokens.Spacing.xxs)
            .background(tagColor.opacity(0.12))
            .clipShape(Capsule())
    }
}

/// 主按钮样式：主色底、白字；禁用态降低透明度；按下态轻微缩放与透明度变化。
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    private let minimumHeight: CGFloat = 48

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(DesignTokens.Typography.bodyEmphasized)
            .foregroundColor(.white)
            .frame(minHeight: minimumHeight)
            .padding(.horizontal, DesignTokens.Spacing.md)
            .background(DesignTokens.Colors.accent)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.medium))
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.5)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(DesignTokens.Motion.quick, value: configuration.isPressed)
    }
}

/// 卡片按下样式：按下时轻微缩放与降透明度。
struct CardPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.92 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(DesignTokens.Motion.quick, value: configuration.isPressed)
    }
}

extension View {
    /// 在页面左边缘挂载向右滑动返回手势；仅当 `isEnabled` 为 true 时生效。
    ///
    /// 命中区域宽度为 `DesignTokens.Layout.edgeSwipeWidth`，滑动位移达到
    /// `edgeSwipeThreshold` 且纵向偏移不超过 60pt 时触发 `action`，不阻挡页面其他区域。
    func edgeSwipeBack(isEnabled: Bool = true,
                       action: @escaping () -> Void) -> some View {
        overlay(alignment: .leading) {
            if isEnabled {
                Color.clear
                    .frame(width: DesignTokens.Layout.edgeSwipeWidth)
                    .frame(maxHeight: .infinity)
                    .gesture(
                        DragGesture(minimumDistance: 20)
                            .onEnded { value in
                                let horizontal = value.translation.width
                                let vertical = abs(value.translation.height)
                                if horizontal >= DesignTokens.Layout.edgeSwipeThreshold,
                                   vertical <= 60 {
                                    action()
                                }
                            }
                    )
                    .accessibilityHidden(true)
            }
        }
    }
}
