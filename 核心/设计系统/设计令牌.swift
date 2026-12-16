import SwiftUI
import UIKit

/// 全局设计令牌：颜色、字体、间距、圆角、布局与动效统一从这里取值。
enum DesignTokens {

    // MARK: - 颜色

    enum Colors {
        /// 动态分组背景。
        static let background = Color(uiColor: .systemGroupedBackground)

        /// 次级分组背景。
        static let secondaryBackground = Color(uiColor: .secondarySystemGroupedBackground)

        /// 卡片 / 输入区底色。
        static let surface = Color(uiColor: .secondarySystemBackground)

        /// 抬升表面底色。
        static let surfaceElevated = Color(uiColor: .systemBackground)

        /// 主文字色。
        static let textPrimary = Color(uiColor: .label)

        /// 次级文字色。
        static let textSecondary = Color(uiColor: .secondaryLabel)

        /// 三级文字色。
        static let textTertiary = Color(uiColor: .tertiaryLabel)

        /// 主色 #476FF2。
        static let accent = Color(uiColor: UIColor(red: 0x47 / 255,
                                                   green: 0x6F / 255,
                                                   blue: 0xF2 / 255,
                                                   alpha: 1))

        /// 主色浅底，深浅色模式下使用不同透明度。
        static let accentSoft = Color(uiColor: UIColor { trait in
            let base = UIColor(red: 0x47 / 255,
                               green: 0x6F / 255,
                               blue: 0xF2 / 255,
                               alpha: 1)
            return base.withAlphaComponent(trait.userInterfaceStyle == .dark ? 0.24 : 0.12)
        })

        /// 分隔线。
        static let separator = Color(uiColor: .separator)

        /// 成功态。
        static let success = Color(uiColor: .systemGreen)

        /// 警告态。
        static let warning = Color(uiColor: .systemOrange)

        /// 危险 / 错误态。
        static let danger = Color(uiColor: .systemRed)
    }

    // MARK: - 字体

    enum Typography {
        static let largeTitle = Font.system(.largeTitle, design: .rounded, weight: .bold)
        static let title = Font.system(.title2, design: .rounded, weight: .semibold)
        static let headline = Font.system(.headline, design: .rounded, weight: .semibold)
        static let body = Font.system(.body)
        static let bodyEmphasized = Font.system(.body, design: .default, weight: .semibold)
        static let subheadline = Font.system(.subheadline)
        static let footnote = Font.system(.footnote)
        static let caption = Font.system(.caption)
    }

    // MARK: - 间距

    enum Spacing {
        static let xxs: CGFloat = 4
        static let xs: CGFloat = 8
        static let sm: CGFloat = 12
        static let md: CGFloat = 16
        static let lg: CGFloat = 24
        static let xl: CGFloat = 32
    }

    // MARK: - 圆角

    enum Radius {
        static let small: CGFloat = 8
        static let medium: CGFloat = 12
        static let large: CGFloat = 18
        static let pill: CGFloat = 999
    }

    // MARK: - 布局

    enum Layout {
        static let pagePadding: CGFloat = 16
        static let minimumTapSize: CGFloat = 44
        static let cardMinHeight: CGFloat = 76
        static let editorMinHeight: CGFloat = 260
        static let edgeSwipeWidth: CGFloat = 24
        static let edgeSwipeThreshold: CGFloat = 72
    }

    // MARK: - 动效

    enum Motion {
        static let quick: Animation = .easeOut(duration: 0.18)
        static let standard: Animation = .easeInOut(duration: 0.25)
    }
}

extension Color {
    /// 从十六进制字符串构造颜色，支持 "#RRGGBB" 与 "RRGGBB"，使用 sRGB；
    /// 非法格式回退为主色。
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
        guard cleaned.count == 6,
              let value = UInt32(cleaned, radix: 16) else {
            self = DesignTokens.Colors.accent
            return
        }
        let red = Double((value >> 16) & 0xFF) / 255
        let green = Double((value >> 8) & 0xFF) / 255
        let blue = Double(value & 0xFF) / 255
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: 1)
    }
}
