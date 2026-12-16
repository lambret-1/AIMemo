import Foundation

/// 智能整理能力档位：系统模型优先，不可用时降级为本地规则整理。
enum AIOrganizeMode: String, CaseIterable, Identifiable, Equatable, Sendable {
    case systemModel
    case ruleBased
    case unavailable

    var id: String { rawValue }

    var title: String {
        switch self {
        case .systemModel:
            return "系统模型整理"
        case .ruleBased:
            return "本地规则整理"
        case .unavailable:
            return "AI 整理不可用"
        }
    }

    var description: String {
        switch self {
        case .systemModel:
            return "使用 iOS 26+ Foundation Models 端侧系统模型整理"
        case .ruleBased:
            return "当前使用本地规则整理，无需网络与额外权限"
        case .unavailable:
            return "AI 增强暂不可用，已降级为本地规则整理"
        }
    }
}

/// 智能整理过程中的错误类型，均携带可读中文描述。
enum AIOrganizeError: Error, LocalizedError, Equatable, Sendable {
    /// 待整理内容为空或纯空白。
    case emptyInput
    /// 当前能力档位不可用。
    case unavailable(String)
    /// 整理结果生成失败。
    case generationFailed(String)

    var errorDescription: String? {
        switch self {
        case .emptyInput:
            return "待整理的内容不能为空"
        case .unavailable(let message):
            return message
        case .generationFailed(let message):
            return message
        }
    }
}

/// 规则化整理后的稳定结果，供界面直接渲染标题、摘要、待办与标签。
struct OrganizeResult: Equatable, Sendable {
    let title: String
    let summary: String
    let todos: [String]
    let tags: [String]

    init(title: String, summary: String, todos: [String], tags: [String]) {
        self.title = title
        self.summary = summary
        self.todos = todos
        self.tags = tags
    }
}

/// 智能整理服务协议；所有实现均为确定性、无网络、无外部权限。
@MainActor
protocol SmartOrganizeServiceProtocol: AnyObject {
    var mode: AIOrganizeMode { get }
    func organize(text: String) async throws -> OrganizeResult
}
