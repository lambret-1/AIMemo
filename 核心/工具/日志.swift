import Foundation
import OSLog

/// 统一应用日志出口：基于 OSLog，消息以 public 隐私级别输出，不记录敏感数据。
enum AppLog {
    static let subsystem: String = BuildConfiguration.bundleIdentifier
    static let category: String = "AIMemo"
    static let logger: Logger = Logger(subsystem: subsystem, category: category)

    static func debug(_ message: String) {
        logger.debug("\(message, privacy: .public)")
    }

    static func info(_ message: String) {
        logger.info("\(message, privacy: .public)")
    }

    static func warning(_ message: String) {
        logger.warning("\(message, privacy: .public)")
    }

    static func error(_ message: String) {
        logger.error("\(message, privacy: .public)")
    }

    static func error(_ error: Error, context: String) {
        logger.error("\(context, privacy: .public): \(error.localizedDescription, privacy: .public)")
    }
}
