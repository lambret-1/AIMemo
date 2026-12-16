import Foundation
import SwiftData

/// 备忘录主模型。
///
/// 关系均为可选类型；反向关系只在父侧（Memo）用 `@Relationship(inverse:)`
/// 声明一次，子侧（TodoItem / Tag / Attachment）保持普通可选属性，避免宏循环。
/// 所有存储属性均带默认值，未使用 unique / deny / externalStorage，保持 CloudKit 兼容。
@Model
final class Memo {
    var id: UUID = UUID()
    var title: String = ""
    var content: String = ""
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var isPinned: Bool = false

    @Relationship(deleteRule: .cascade, inverse: \TodoItem.memo)
    var todos: [TodoItem]? = nil

    @Relationship(deleteRule: .nullify, inverse: \Tag.memos)
    var tags: [Tag]? = nil

    @Relationship(deleteRule: .cascade, inverse: \Attachment.memo)
    var attachments: [Attachment]? = nil

    init(id: UUID = UUID(),
         title: String = "",
         content: String = "",
         createdAt: Date = Date(),
         updatedAt: Date = Date(),
         isPinned: Bool = false) {
        self.id = id
        self.title = title
        self.content = content
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.isPinned = isPinned
    }

    /// 待办按 `order` 升序；`order` 相同时按 `createdAt` 升序。
    var sortedTodos: [TodoItem] {
        (todos ?? []).sorted { lhs, rhs in
            if lhs.order != rhs.order {
                return lhs.order < rhs.order
            }
            return lhs.createdAt < rhs.createdAt
        }
    }

    /// 标签按名称本地化升序。
    var sortedTags: [Tag] {
        (tags ?? []).sorted { lhs, rhs in
            lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }

    /// 附件按创建时间升序。
    var sortedAttachments: [Attachment] {
        (attachments ?? []).sorted { lhs, rhs in
            lhs.createdAt < rhs.createdAt
        }
    }

    /// 去空白后的标题；为空时返回占位标题。
    var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "无标题备忘录" : trimmed
    }

    /// 正文预览：去首尾空白，为空返回占位文案，最长 80 字符。
    var previewText: String {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return "暂无正文"
        }
        let maxLength = 80
        let endIndex = trimmed.index(trimmed.startIndex,
                                     offsetBy: min(maxLength, trimmed.count))
        return String(trimmed[..<endIndex])
    }

    /// 已完成待办数量。
    var completedTodoCount: Int {
        sortedTodos.filter(\.isCompleted).count
    }

    /// 待办进度文案，例如 "2/5"。
    var todoProgressText: String {
        "\(completedTodoCount)/\(sortedTodos.count)"
    }
}
