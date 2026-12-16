import Foundation

/// 当前版本智能整理能力检测：本版本不依赖端侧大模型，稳定降级为本地规则整理。
@MainActor
enum AICapabilityDetector {
    /// 环境变量 `AIMEMO_AI_MODE` 取值为 `unavailable` 时标记能力不可用；其余情况均为本地规则整理。
    static func currentMode() -> AIOrganizeMode {
        let mode = ProcessInfo.processInfo.environment["AIMEMO_AI_MODE"]
        if mode == "unavailable" {
            return .unavailable
        }
        return .ruleBased
    }

    /// 始终提供规则化兜底服务；即使能力标记不可用也不崩溃。
    static func makeService() -> any SmartOrganizeServiceProtocol {
        BasicOrganizeService()
    }

    /// 各能力档位对应的中文降级说明。
    static func description(for mode: AIOrganizeMode) -> String {
        switch mode {
        case .ruleBased:
            return "当前使用本地规则整理，无需网络与额外权限"
        case .unavailable:
            return "AI 增强暂不可用，已降级为本地规则整理"
        }
    }
}
