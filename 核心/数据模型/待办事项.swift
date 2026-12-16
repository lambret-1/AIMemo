import Foundation
import SwiftData

/// 备忘录下的待办事项。
///
/// `memo` 为普通可选属性，反向关系在父侧 `Memo.todos` 声明。
@Model
final class TodoItem {
    var id: UUID = UUID()
    var title: String = ""
    var isCompleted: Bool = false
    var order: Int = 0
    var createdAt: Date = Date()
    var memo: Memo? = nil

    init(id: UUID = UUID(),
         title: String = "",
         isCompleted: Bool = false,
         order: Int = 0,
         createdAt: Date = Date()) {
        self.id = id
        self.title = title
        self.isCompleted = isCompleted
        self.order = order
        self.createdAt = createdAt
    }
}
