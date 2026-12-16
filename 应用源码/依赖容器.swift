import Foundation
import Observation
import SwiftData

/// 应用根依赖容器：持有 SwiftData 容器、仓库、同步服务与智能整理服务。
/// 所有跨页面共享的实例在此一次性装配；容器创建失败统一映射为持久化错误，不崩溃。
@Observable
@MainActor
final class AppDependencies {

    /// SwiftData 容器；不参与观测，避免容器对象被观察机制跟踪。
    @ObservationIgnored let modelContainer: ModelContainer

    /// 备忘录数据仓库，基于容器主上下文装配。
    let repository: MemoRepository

    /// 本地模拟同步服务。
    let syncService: LocalSyncService

    /// 本地规则化智能整理服务。
    let organizeService: BasicOrganizeService

    /// 当前 AI 整理能力模式（由能力检测器判定）。
    let aiCapability: AIOrganizeMode

    /// 当前 AI 整理能力的中文说明。
    let aiCapabilityDescription: String

    /// 装配根依赖。
    /// - Parameter inMemory: 传入 true 使用内存容器（预览 / 测试场景），同步延迟置零；
    ///   传入 false 使用持久化容器，使用默认同步延迟。
    /// - Throws: 容器创建失败映射为 `AppError.persistenceFailed`；其他可识别错误原样保留，
    ///   未知错误统一映射为 `AppError.persistenceFailed`。
    init(inMemory: Bool = false) throws {
        do {
            let container: ModelContainer
            if inMemory {
                container = try DataContainer.makeInMemory()
            } else {
                container = try DataContainer.makePersistent()
            }
            modelContainer = container
            repository = MemoRepository(modelContext: container.mainContext)
            let delay = inMemory ? 0 : BuildConfiguration.defaultSyncDelayNanoseconds
            syncService = LocalSyncService(simulatedDelayNanoseconds: delay)
            organizeService = BasicOrganizeService()
            aiCapability = AICapabilityDetector.currentMode()
            aiCapabilityDescription = AICapabilityDetector.description(for: aiCapability)
        } catch let error as AppError {
            throw error
        } catch {
            throw AppError.persistenceFailed(error.localizedDescription)
        }
    }

    /// 预览 / 测试用依赖：使用内存容器，不写入持久化存储。
    static func preview() throws -> AppDependencies {
        try AppDependencies(inMemory: true)
    }
}
