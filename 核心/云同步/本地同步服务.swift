import Foundation
import Observation

/// CloudKit 同步接口的本地可测试实现。
///
/// 不发起真实网络请求：通过可配置的模拟延迟演示同步状态流转。
/// 状态经 `@Observable` 暴露给界面，初始为空闲、无成功记录、无待同步变更。
@Observable
@MainActor
final class LocalSyncService: SyncServiceProtocol {

    private(set) var status: SyncStatus
    private(set) var lastSyncedAt: Date?
    private(set) var pendingChangeCount: Int

    /// 模拟同步延迟（纳秒）；为 0 时不等待。
    private let simulatedDelayNanoseconds: UInt64

    init(simulatedDelayNanoseconds: UInt64 = BuildConfiguration.defaultSyncDelayNanoseconds) {
        self.simulatedDelayNanoseconds = simulatedDelayNanoseconds
        self.status = .idle
        self.lastSyncedAt = nil
        self.pendingChangeCount = 0
    }

    /// 记录本地产生一条待同步变更；若当前正在同步，不覆盖同步中状态。
    func markPending() {
        pendingChangeCount += 1
        if status != .syncing {
            status = .idle
        }
    }

    /// 触发一次本地模拟同步。
    ///
    /// 已处于同步中时直接返回；延迟期间等待模拟时长。成功后记录同步时间、
    /// 清空待同步计数并置为已同步；被取消时回到空闲并原样抛出取消错误；
    /// 其他失败置为失败状态并抛出 `AppError.operationFailed`。
    func synchronize() async throws {
        if status == .syncing {
            return
        }
        status = .syncing
        do {
            if simulatedDelayNanoseconds > 0 {
                try await Task.sleep(nanoseconds: simulatedDelayNanoseconds)
            }
            let now = Date()
            lastSyncedAt = now
            pendingChangeCount = 0
            status = .synced(now)
        } catch let cancellationError as CancellationError {
            status = .idle
            throw cancellationError
        } catch {
            status = .failed(error.localizedDescription)
            throw AppError.operationFailed(error.localizedDescription)
        }
    }
}
