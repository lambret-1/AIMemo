import Foundation
import SwiftData

/// 标签模型，可被多条备忘录共享。
///
/// `memos` 为普通可选属性，反向关系在父侧 `Memo.tags` 声明。
@Model
final class Tag {
    var id: UUID = UUID()
    var name: String = ""
    var colorHex: String = "#4F7CFF"
    var createdAt: Date = Date()
    var memos: [Memo]? = nil

    init(id: UUID = UUID(),
         name: String = "",
         colorHex: String = "#4F7CFF",
         createdAt: Date = Date()) {
        self.id = id
        self.name = name
        self.colorHex = colorHex
        self.createdAt = createdAt
    }
}
