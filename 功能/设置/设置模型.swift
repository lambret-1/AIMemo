import Foundation
import Observation

/// 设置页视图模型：暴露版本信息、同步状态、AI / 语音能力，并提供手动同步与清空全部数据操作。
@Observable
@MainActor
final class SettingsViewModel {

    /// 应用根依赖，设置页通过它访问仓库、同步服务与监视器。
    private let dependencies: AppDependencies

    /// 是否正在清空全部数据。
    var isClearing: Bool

    /// 是否正在同步。
    var isSyncing: Bool

    /// 操作失败的中文错误信息。
    var errorMessage: String?

    /// 成功提示信息。
    var infoMessage: String?

    init(dependencies: AppDependencies) {
        self.dependencies = dependencies
        self.isClearing = false
        self.isSyncing = false
        self.errorMessage = nil
        self.infoMessage = nil
    }

    /// 应用名称。
    var appName: String {
        BuildConfiguration.appName
    }

    /// 对外完整版本号。
    var fullVersion: String {
        BuildConfiguration.fullVersion
    }

    /// Bundle 标识。
    var bundleIdentifier: String {
        BuildConfiguration.bundleIdentifier
    }

    /// 当前同步状态。
    var syncStatus: SyncStatus {
        dependencies.syncService.status
    }

    /// 同步后端描述（CloudKit 就绪或本地降级原因）。
    var syncBackendDescription: String {
        dependencies.syncService.modeDescription
    }

    /// 待同步变更数量。
    var pendingChangeCount: Int {
        dependencies.syncService.pendingChangeCount
    }

    /// 上次成功同步时间。
    var lastSyncedAt: Date? {
        dependencies.syncService.lastSyncedAt
    }

    /// AI 整理能力标题。
    var aiCapabilityTitle: String {
        dependencies.aiCapability.title
    }

    /// AI 整理能力说明。
    var aiCapabilityDescription: String {
        dependencies.aiCapabilityDescription
    }

    /// 语音转写能力。
    var speechCapability: SpeechTranscriptionCapability {
        dependencies.speechService.capability
    }

    /// 是否允许触发同步（同步进行中禁用）。
    var isSyncEnabled: Bool {
        !isSyncing
    }

    /// 手动触发一次同步；防重入，成功刷新监视器并写入成功提示，失败写入中文错误。
    func synchronize() async {
        guard !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }
        do {
            try await dependencies.syncService.synchronize()
            dependencies.syncMonitor.refresh()
            infoMessage = "同步已完成"
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
            infoMessage = nil
        }
    }

    /// 清空全部本地备忘录、待办、标签与附件；防重入，成功标记待同步并刷新监视器。
    func clearAllData() async {
        guard !isClearing else { return }
        isClearing = true
        defer { isClearing = false }
        do {
            try dependencies.repository.deleteAll()
            dependencies.syncService.markPending()
            dependencies.syncMonitor.refresh()
            infoMessage = "已清空全部本地备忘录"
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
            infoMessage = nil
        }
    }

    /// 清空错误提示。
    func clearError() {
        errorMessage = nil
    }

    /// 清空成功提示。
    func clearInfo() {
        infoMessage = nil
    }
}
