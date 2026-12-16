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
