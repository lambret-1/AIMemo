import Foundation

/// 应用内可独立全屏呈现的路由。
/// - memoEditor(UUID?)：传入 nil 表示新建备忘录，传入已有 ID 表示编辑备忘录。
/// - memoDetail(UUID)：查看指定备忘录详情。
enum AppRoute: Hashable, Identifiable {
    case memoEditor(UUID?)
    case memoDetail(UUID)

    /// 路由唯一标识，用于 fullScreenCover(item:) 区分不同页面。
    var id: String {
        switch self {
        case .memoEditor(let memoID):
            guard let memoID else {
                return "editor-new"
            }
            return "editor-\(memoID.uuidString)"
        case .memoDetail(let memoID):
            return "detail-\(memoID.uuidString)"
        }
    }

    /// 页面导航标题。
    var title: String {
        switch self {
        case .memoEditor(let memoID):
            return memoID == nil ? "新建备忘录" : "编辑备忘录"
        case .memoDetail:
            return "备忘录详情"
        }
    }
}

/// 根 TabView 的三个顶级标签页。
enum AppTab: String, CaseIterable, Hashable, Identifiable, Sendable {
    case memos
    case search
    case settings

    /// 标签唯一标识，取原始值。
    var id: String { rawValue }

    /// 标签显示标题。
    var title: String {
        switch self {
        case .memos:
            return "备忘录"
        case .search:
            return "搜索"
        case .settings:
            return "设置"
        }
    }

    /// 标签 SF Symbol 名称。
    var systemImageName: String {
        switch self {
        case .memos:
            return "note.text"
        case .search:
            return "magnifyingglass"
        case .settings:
            return "gearshape"
        }
    }
}
