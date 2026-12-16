import Foundation

/// 当前版本智能整理能力检测：系统端侧模型优先，不可用时保持本地规则/环境变量降级。
@MainActor
enum AICapabilityDetector {
    /// 能力档位判定：系统模型可用时优先 `.systemModel`；否则按环境变量降级逻辑处理。
    static func currentMode() -> AIOrganizeMode {
        if SystemModelOrganizeService.isSystemModelAvailable {
            return .systemModel
        }
        let mode = ProcessInfo.processInfo.environment["AIMEMO_AI_MODE"]
        if mode == "unavailable" {
            return .unavailable
        }
        return .ruleBased
    }

    /// 返回带规则化兜底的系统模型整理服务；任何模型失败均静默降级，不崩溃。
    static func makeService() -> any SmartOrganizeServiceProtocol {
        SystemModelOrganizeService()
    }

    /// 各能力档位对应的中文说明。
    static func description(for mode: AIOrganizeMode) -> String {
        switch mode {
        case .systemModel:
            return "当前设备支持系统端侧模型，将优先使用系统模型整理"
        case .ruleBased:
            return "当前使用本地规则整理，无需网络与额外权限"
        case .unavailable:
            return "AI 增强暂不可用，已降级为本地规则整理"
        }
    }
}
