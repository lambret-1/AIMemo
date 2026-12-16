import Foundation
import Observation
import SwiftData

/// 应用根依赖容器：持有 SwiftData 容器、仓库、同步服务、监视器、智能整理与语音服务。
/// 所有跨页面共享的实例在此一次性装配；容器创建失败统一映射为持久化错误，不崩溃。
@Observable
@MainActor
final class AppDependencies {

    /// SwiftData 容器；不参与观测，避免容器对象被观察机制跟踪。
    @ObservationIgnored let modelContainer: ModelContainer

    /// 备忘录数据仓库，基于容器主上下文装配。
    let repository: MemoRepository

    /// 云端同步服务（含本地降级兜底）。
    let syncService: CloudSyncService

    /// 同步状态监视器，负责周期性刷新与待变更自动同步。
    let syncMonitor: SyncMonitor

    /// 智能整理服务（协议存在类型，可在系统模型与本地规则之间切换）。
    let organizeService: any SmartOrganizeServiceProtocol

    /// 语音转写服务。
    let speechService: SpeechTranscriptionService

    /// 当前 AI 整理能力模式（由整理服务上报）。
    let aiCapability: AIOrganizeMode

    /// 当前 AI 整理能力的中文说明。
    let aiCapabilityDescription: String

    /// 装配根依赖。
    /// - Parameter inMemory: 传入 true 使用内存容器（预览 / 测试 / 界面测试场景），同步延迟置零且不启用 CloudKit；
    ///   传入 false 使用持久化容器，按设备能力决定是否启用 CloudKit。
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

            let localService = LocalSyncService(
                simulatedDelayNanoseconds: inMemory ? 0 : BuildConfiguration.defaultSyncDelayNanoseconds
            )
            let cloudEnabled = !inMemory && CloudSyncService.defaultCloudKitEnabled
            syncService = CloudSyncService(localService: localService, cloudKitEnabled: cloudEnabled)
            syncMonitor = SyncMonitor(syncService: syncService)

            let organizer = SystemModelOrganizeService()
            organizeService = organizer
            speechService = SpeechTranscriptionService()

            aiCapability = organizer.mode
            aiCapabilityDescription = AICapabilityDetector.description(for: aiCapability)
        } catch let error as AppError {
            throw error
        } catch {
            throw AppError.persistenceFailed(error.localizedDescription)
        }
    }

    /// 预览 / 测试用依赖：使用内存容器，不写入持久化存储，不启用 CloudKit。
    static func preview() throws -> AppDependencies {
        try AppDependencies(inMemory: true)
    }
}
