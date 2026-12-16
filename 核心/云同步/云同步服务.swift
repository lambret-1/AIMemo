import Foundation
import Observation
import CloudKit

/// CloudKit 后端可用状态：可用为私有数据库就绪；降级为携带中文原因的本地同步。
enum CloudSyncBackendState: Equatable, Sendable {

    /// CloudKit 私有数据库可用。
    case cloudKitAvailable

    /// 已降级为本地同步，附带可读原因。
    case localFallback(String)

    /// 是否处于 CloudKit 可用状态。
    var isCloudAvailable: Bool {
        switch self {
        case .cloudKitAvailable:
            return true
        case .localFallback:
            return false
        }
    }

    /// 界面展示的后端状态说明。
    var description: String {
        switch self {
        case .cloudKitAvailable:
            return "CloudKit 私有数据库已就绪"
        case .localFallback(let reason):
            return reason
        }
    }
}

/// CloudKit 同步过程中的错误类型。
enum CloudSyncError: Error, LocalizedError, Equatable, Sendable {

    /// iCloud 账户不可用（未登录、受限或无法判定）。
    case accountUnavailable

    /// 私有数据库写入失败，附带可读描述。
    case cloudWriteFailed(String)

    var errorDescription: String? {
        switch self {
        case .accountUnavailable:
            return "iCloud 账户不可用，请确认已登录 iCloud"
        case .cloudWriteFailed(let message):
            return message
        }
    }
}

/// CloudKit 优先、本地兜底的同步服务。
///
/// 未签名 / 无 entitlement / 未启用 CloudKit 时默认不创建 `CKContainer`，
/// 直接进入本地降级模式，不发起网络请求、不崩溃。CloudKit 任一环节失败时
/// 也转为本地降级并继续走本地同步。状态经 `@Observable` 暴露给界面。
@Observable
@MainActor
final class CloudSyncService: SyncServiceProtocol {

    private(set) var status: SyncStatus
    private(set) var lastSyncedAt: Date?
    private(set) var pendingChangeCount: Int
    private(set) var backendState: CloudSyncBackendState

    private let localService: LocalSyncService
    private let container: CKContainer?

    /// 默认是否启用 CloudKit：仅当环境变量 `AIMEMO_ENABLE_CLOUDKIT == "1"`
    /// 且存在 ubiquity 身份令牌时为 true；其余情况默认 false。
    static var defaultCloudKitEnabled: Bool {
        let enabled = ProcessInfo.processInfo.environment["AIMEMO_ENABLE_CLOUDKIT"] == "1"
        let hasToken = FileManager.default.ubiquityIdentityToken != nil
        return enabled && hasToken
    }

    init(localService: LocalSyncService? = nil,
         cloudKitEnabled: Bool? = nil,
         containerIdentifier: String? = nil) {
        let resolvedLocalService = localService ?? LocalSyncService()
        let resolvedCloudKitEnabled = cloudKitEnabled ?? CloudSyncService.defaultCloudKitEnabled
        self.localService = resolvedLocalService

        let hasToken = FileManager.default.ubiquityIdentityToken != nil
        if resolvedCloudKitEnabled && hasToken {
            let resolvedContainer: CKContainer
            if let identifier = containerIdentifier, !identifier.isEmpty {
                resolvedContainer = CKContainer(identifier: identifier)
            } else {
                resolvedContainer = CKContainer.default()
            }
            self.container = resolvedContainer
            self.backendState = .cloudKitAvailable
        } else {
            self.container = nil
            if !resolvedCloudKitEnabled {
                self.backendState = .localFallback("未签名或未启用 iCloud，已使用本地同步")
            } else {
                self.backendState = .localFallback("未检测到 iCloud 登录，已使用本地同步")
            }
        }

        self.status = resolvedLocalService.status
        self.lastSyncedAt = resolvedLocalService.lastSyncedAt
        self.pendingChangeCount = resolvedLocalService.pendingChangeCount
    }

    /// 后端状态的中文说明，供设置页与状态视图展示。
    var modeDescription: String {
        backendState.description
    }

    /// 记录待同步变更，同步本地计数；不覆盖正在进行的同步状态。
    func markPending() {
        localService.markPending()
        pendingChangeCount = localService.pendingChangeCount
        if status != .syncing {
            status = .idle
        }
    }

    /// 触发一次同步：先尝试 CloudKit 私有库心跳写入，失败转本地降级；随后执行本地同步。
    func synchronize() async throws {
        if status == .syncing {
            return
        }
        status = .syncing

        if backendState == .cloudKitAvailable, let container = container {
            do {
                let accountStatus = try await container.accountStatus()
                guard accountStatus == .available else {
                    throw CloudSyncError.accountUnavailable
                }
                let recordID = CKRecord.ID(recordName: "global-sync-state")
                let record = CKRecord(recordType: "AIMemoSyncState", recordID: recordID)
                record["lastSyncedAt"] = Date() as NSDate
                _ = try await container.privateCloudDatabase.save(record)
            } catch {
                backendState = .localFallback("CloudKit 不可用：\(error.localizedDescription)，已使用本地同步")
            }
        }

        do {
            try await localService.synchronize()
            lastSyncedAt = localService.lastSyncedAt
            pendingChangeCount = localService.pendingChangeCount
            status = localService.status
        } catch let cancellationError as CancellationError {
            status = .idle
            throw cancellationError
        } catch {
            status = .failed(error.localizedDescription)
            throw AppError.operationFailed(error.localizedDescription)
        }
    }
}
