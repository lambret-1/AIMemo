import Foundation
import SwiftData

/// 应用 SwiftData 容器装配入口。
///
/// 统一使用契约冻结的四个模型组建 `Schema`；本地持久化与内存容器均显式指定
/// `cloudKitDatabase: .none`，避免缺少 CloudKit entitlement 时启动失败；
/// 模型本身保持 CloudKit 兼容。容器创建失败统一映射为 `AppError.persistenceFailed`。
@MainActor
enum DataContainer {

    /// 应用全部 SwiftData 模型类型。
    static let schema: Schema = Schema([
        Memo.self,
        TodoItem.self,
        Tag.self,
        Attachment.self
    ])

    /// 创建仅存在于内存的容器，供预览、单元测试与临时会话使用。
    static func makeInMemory() throws -> ModelContainer {
        let configuration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: true,
            cloudKitDatabase: .none
        )
        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            throw AppError.persistenceFailed(error.localizedDescription)
        }
    }

    /// 创建落盘持久化的容器，供正式会话使用。
    static func makePersistent() throws -> ModelContainer {
        let configuration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: false,
            cloudKitDatabase: .none
        )
        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            throw AppError.persistenceFailed(error.localizedDescription)
        }
    }
}
