import Foundation

/// 应用全局错误类型，覆盖持久化、输入校验、资源未找到与通用操作失败四类场景。
/// 所有 case 携带可展示的中文说明，禁止在调用方崩溃或吞错。
enum AppError: Error, LocalizedError, Equatable, Sendable {
    case persistenceFailed(String)
    case validationFailed(String)
    case notFound(String)
    case operationFailed(String)

    var errorDescription: String? {
        switch self {
        case .persistenceFailed(let message):
            return "数据持久化失败：\(message)"
        case .validationFailed(let message):
            return "输入校验失败：\(message)"
        case .notFound(let message):
            return "未找到内容：\(message)"
        case .operationFailed(let message):
            return "操作失败：\(message)"
        }
    }
}

/// 应用构建期只读配置：名称、Bundle 标识、版本号与同步默认延迟。
/// Bundle 信息缺失时回退到内置默认值，不使用强制解包。
enum BuildConfiguration {

    /// 应用展示名称。
    static let appName: String = "AI备忘录"

    /// Bundle 标识；缺失或为空时回退到工程默认标识。
    static let bundleIdentifier: String = {
        if let identifier = Bundle.main.bundleIdentifier, !identifier.isEmpty {
            return identifier
        }
        return "com.lambret.AIMemo"
    }()

    /// 短版本号（CFBundleShortVersionString）；缺失或为空时回退 "1.0.0"。
    static let displayVersion: String = {
        if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
           !version.isEmpty {
            return version
        }
        return "1.0.0"
    }()

    /// 构建号（CFBundleVersion）；缺失或为空时回退 "1"。
    static let buildNumber: String = {
        if let number = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
           !number.isEmpty {
            return number
        }
        return "1"
    }()

    /// 对外完整版本号：短版本号（构建号）。
    static let fullVersion: String = "\(displayVersion) (\(buildNumber))"

    /// 最低支持的 iOS 版本。
    static let minimumIOSVersion: String = "17.0"

    /// 本地模拟同步的默认延迟（纳秒）。
    static let defaultSyncDelayNanoseconds: UInt64 = 350_000_000
}
