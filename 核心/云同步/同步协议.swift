import Foundation

/// 本地同步状态枚举，供界面展示稳定的中文状态文案与系统图标。
enum SyncStatus: Equatable, Sendable {

    /// 有待同步变更，尚未开始同步。
    case idle

    /// 正在同步。
    case syncing

    /// 最近一次同步成功，携带完成时间。
    case synced(Date)

    /// 最近一次同步失败，携带可读错误描述。
    case failed(String)

    /// 界面展示的中文状态文案。
    var title: String {
        switch self {
        case .idle:
            return "待同步"
        case .syncing:
            return "同步中…"
        case .synced:
            return "已同步"
        case .failed:
            return "同步失败"
        }
    }

    /// 对应 SF Symbol 名称。
    var systemImageName: String {
        switch self {
        case .idle:
            return "icloud"
        case .syncing:
            return "arrow.triangle.2.circlepath"
        case .synced:
            return "checkmark.icloud"
        case .failed:
            return "exclamationmark.icloud"
        }
    }
}

/// 云同步服务抽象，本地实现与未来 CloudKit 实现共用同一契约。
@MainActor
protocol SyncServiceProtocol: AnyObject {

    /// 当前同步状态。
    var status: SyncStatus { get }

    /// 最近一次成功同步时间；尚无成功记录时为 `nil`。
    var lastSyncedAt: Date? { get }

    /// 触发一次同步；成功后更新状态，失败时抛出映射后的错误。
    func synchronize() async throws

    /// 记录本地产生待同步变更，不覆盖正在进行的同步状态。
    func markPending()
}
