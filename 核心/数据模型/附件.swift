import Foundation
import SwiftData

/// 附件类型分类。
enum AttachmentKind: String, Codable, CaseIterable, Sendable {
    case image
    case audio
    case document

    /// 中文展示名称。
    var displayName: String {
        switch self {
        case .image: return "图片"
        case .audio: return "音频"
        case .document: return "文档"
        }
    }

    /// 对应 SF Symbol 名称。
    var systemImageName: String {
        switch self {
        case .image: return "photo"
        case .audio: return "waveform"
        case .document: return "doc.text"
        }
    }
}

/// 附件元数据模型；实际文件不落库，仅保存引用信息。
///
/// `memo` 为普通可选属性，反向关系在父侧 `Memo.attachments` 声明。
@Model
final class Attachment {
    var id: UUID = UUID()
    var fileName: String = ""
    var kind: AttachmentKind = AttachmentKind.document
    var byteSize: Int = 0
    var createdAt: Date = Date()
    var memo: Memo? = nil

    init(id: UUID = UUID(),
         fileName: String = "",
         kind: AttachmentKind = .document,
         byteSize: Int = 0,
         createdAt: Date = Date()) {
        self.id = id
        self.fileName = fileName
        self.kind = kind
        self.byteSize = byteSize
        self.createdAt = createdAt
    }
}
