import Foundation

/// 中文日期格式化工具：基于 zh_CN 本地化与 Calendar.current 判断今天/昨天/同年/跨年。
/// 标记 @MainActor，避免共享 DateFormatter 的线程安全问题。
@MainActor
enum DateFormatting {

    /// 完整日期时间：yyyy年MM月dd日 HH:mm。
    static func fullString(for date: Date) -> String {
        makeFormatter(format: "yyyy年MM月dd日 HH:mm").string(from: date)
    }

    /// 相对日期：今天 HH:mm / 昨天 HH:mm / 同年 MM月dd日 HH:mm / 跨年 yyyy年MM月dd日。
    static func relativeString(for date: Date, relativeTo now: Date = Date()) -> String {
        let calendar = Calendar.current

        if calendar.isDate(date, inSameDayAs: now) {
            return "今天 " + makeFormatter(format: "HH:mm").string(from: date)
        }

        let yesterday = calendar.date(byAdding: .day, value: -1, to: now) ?? now
        if calendar.isDate(date, inSameDayAs: yesterday) {
            return "昨天 " + makeFormatter(format: "HH:mm").string(from: date)
        }

        if calendar.component(.year, from: date) == calendar.component(.year, from: now) {
            return makeFormatter(format: "MM月dd日 HH:mm").string(from: date)
        }

        return makeFormatter(format: "yyyy年MM月dd日").string(from: date)
    }

    /// 完整日期时间（含秒）：yyyy年MM月dd日 HH:mm:ss。
    static func fullDateTime(for date: Date) -> String {
        makeFormatter(format: "yyyy年MM月dd日 HH:mm:ss").string(from: date)
    }

    // MARK: - 工具

    private static func makeFormatter(format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.calendar = Calendar.current
        formatter.dateFormat = format
        return formatter
    }
}
