import Foundation
import Observation

/// 周期性同步监视器：按固定间隔轮询同步服务，有待同步变更且非同步中时自动触发同步。
///
/// 周期任务通过 `[weak self]` 持有，避免循环引用；`start()`/`stop()` 幂等，
/// `stop()` 仅取消后台任务，不修改同步状态。状态经 `@Observable` 暴露给界面。
@Observable
@MainActor
final class SyncMonitor {

    let syncService: CloudSyncService

    private(set) var isMonitoring: Bool
    private(set) var status: SyncStatus
    private(set) var lastSyncedAt: Date?
    private(set) var pendingChangeCount: Int
    private(set) var backendState: CloudSyncBackendState
    private(set) var lastError: String?

    private var monitorTask: Task<Void, Never>?
    private let intervalNanoseconds: UInt64

    init(syncService: CloudSyncService,
         intervalNanoseconds: UInt64 = 30_000_000_000) {
        self.syncService = syncService
        self.intervalNanoseconds = intervalNanoseconds
        self.isMonitoring = false
        self.status = syncService.status
        self.lastSyncedAt = syncService.lastSyncedAt
        self.pendingChangeCount = syncService.pendingChangeCount
        self.backendState = syncService.backendState
        self.lastError = nil
    }

    /// 当前状态对应的中文标题。
    var statusTitle: String {
        syncService.status.title
    }

    /// 当前状态对应的 SF Symbol 名称。
    var statusSystemImageName: String {
        syncService.status.systemImageName
    }

    /// 启动周期监听；重复调用为幂等，不重复创建任务。
    func start() {
        guard !isMonitoring else {
            return
        }
        isMonitoring = true
        refresh()

        let interval = intervalNanoseconds
        monitorTask = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    try await Task.sleep(nanoseconds: interval)
                } catch {
                    break
                }
                guard let self = self else {
                    return
                }
                self.refresh()
                if self.pendingChangeCount > 0, self.status != .syncing {
                    await self.synchronizeNow()
                }
            }
        }
    }

    /// 停止周期监听并取消任务；不修改同步状态。
    func stop() {
        monitorTask?.cancel()
        monitorTask = nil
        isMonitoring = false
    }

    /// 从同步服务复制最新状态；不修改 `lastError`。
    func refresh() {
        status = syncService.status
        lastSyncedAt = syncService.lastSyncedAt
        pendingChangeCount = syncService.pendingChangeCount
        backendState = syncService.backendState
    }

    /// 立即触发一次同步；成功清空错误，失败写入中文错误描述，最后刷新状态。
    func synchronizeNow() async {
        do {
            try await syncService.synchronize()
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
        refresh()
    }

    /// 记录本地产生待同步变更，并刷新本地缓存状态。
    func markPending() {
        syncService.markPending()
        refresh()
    }
}
