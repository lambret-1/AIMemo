import Foundation

/// 本地规则化整理服务：确定性、无网络、无外部权限、无第三方依赖。
@MainActor
final class BasicOrganizeService: SmartOrganizeServiceProtocol {
    let mode: AIOrganizeMode = .ruleBased

    /// 标题/摘要行首列表标记（含勾选框、圆点与阿拉伯数字序号）。
    private static let linePrefixRegex: NSRegularExpression? = compileRegex(
        pattern: #"^\s*(?:-\s*\[[xX ]\]\s*|\[\s*\]\s*|\[[xX]\]\s*|\[\]\s*|[-*•]\s*|\d+[.、)]\s*)"#
    )

    /// 待办行首列表标记，数字序号不限位数。
    private static let todoPrefixRegex: NSRegularExpression? = compileRegex(
        pattern: #"^\s*(?:-\s*\[[xX ]\]\s*|-\s+|\*\s+|•\s+|\[\s*\]\s*|\[[xX]\]\s*|\[\]\s*|\d+[.、)]\s+)"#
    )

    /// 标签提取正则：# 后跟随字母、数字、下划线或连字符。
    private static let tagRegex: NSRegularExpression? = compileRegex(
        pattern: #"#([\p{L}\p{N}_-]+)"#
    )

    private static let titleMaxLength = 18
    private static let summaryMaxLength = 280
    private static let todoMaxCount = 12
    private static let tagMaxCount = 6

    func organize(text: String) async throws -> OrganizeResult {
        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedText.isEmpty else {
            throw AIOrganizeError.emptyInput
        }

        let lines = trimmedText
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard !lines.isEmpty else {
            throw AIOrganizeError.emptyInput
        }

        let title = Self.makeTitle(from: lines[0])
        let todos = Self.makeTodos(from: lines)
        let tags = Self.makeTags(from: trimmedText, todos: todos)
        let summary = Self.makeSummary(from: lines)

        return OrganizeResult(title: title, summary: summary, todos: todos, tags: tags)
    }

    // MARK: - 标题

    private static func makeTitle(from line: String) -> String {
        var candidate = stripListPrefix(line, regex: linePrefixRegex)
        candidate = candidate.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        candidate = collapseWhitespace(candidate)

        if candidate.isEmpty {
            return "未命名备忘录"
        }

        if candidate.count > titleMaxLength {
            let end = candidate.index(candidate.startIndex, offsetBy: titleMaxLength)
            candidate = String(candidate[..<end])
        }
        return candidate
    }

    // MARK: - 待办

    private static func makeTodos(from lines: [String]) -> [String] {
        var todos: [String] = []
        guard let regex = todoPrefixRegex else {
            return todos
        }
        for line in lines {
            guard let remainder = matchPrefixRemainder(line, regex: regex) else {
                continue
            }
            let item = remainder.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !item.isEmpty else {
                continue
            }
            todos.append(item)
            if todos.count >= todoMaxCount {
                break
            }
        }
        return todos
    }

    // MARK: - 标签

    private static func makeTags(from text: String, todos: [String]) -> [String] {
        var tags: [String] = []
        var seenLowercased = Set<String>()

        if let regex = tagRegex {
            let fullRange = NSRange(text.startIndex..., in: text)
            let matches = regex.matches(in: text, range: fullRange)
            for match in matches {
                guard match.numberOfRanges >= 2 else {
                    continue
                }
                guard let tagRange = Range(match.range(at: 1), in: text) else {
                    continue
                }
                let tag = String(text[tagRange]).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !tag.isEmpty else {
                    continue
                }
                let key = tag.lowercased()
                guard !seenLowercased.contains(key) else {
                    continue
                }
                seenLowercased.insert(key)
                tags.append(tag)
                if tags.count >= tagMaxCount {
                    break
                }
            }
        }

        if !todos.isEmpty {
            let todoTag = "待办"
            if !seenLowercased.contains(todoTag.lowercased()) && tags.count < tagMaxCount {
                tags.append(todoTag)
            }
        }

        return tags
    }

    // MARK: - 摘要

    private static func makeSummary(from lines: [String]) -> String {
        let stripped = lines.map { line -> String in
            let content = stripListPrefix(line, regex: linePrefixRegex)
            return collapseWhitespace(content)
        }
        var summary = stripped.joined(separator: "\n")

        if summary.count > summaryMaxLength {
            let end = summary.index(summary.startIndex, offsetBy: summaryMaxLength)
            summary = String(summary[..<end]) + "…"
        }
        return summary
    }

    // MARK: - 工具

    private static func stripListPrefix(_ line: String, regex: NSRegularExpression?) -> String {
        guard let regex = regex,
              let remainder = matchPrefixRemainder(line, regex: regex) else {
            return line
        }
        return remainder
    }

    private static func matchPrefixRemainder(_ line: String, regex: NSRegularExpression) -> String? {
        let range = NSRange(line.startIndex..., in: line)
        guard let match = regex.firstMatch(in: line, range: range),
              let matchedRange = Range(match.range, in: line) else {
            return nil
        }
        let remainder = line[matchedRange.upperBound...]
        return String(remainder)
    }

    private static func collapseWhitespace(_ string: String) -> String {
        let tokens = string
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
        return tokens.joined(separator: " ")
    }

    private static func compileRegex(pattern: String) -> NSRegularExpression? {
        do {
            return try NSRegularExpression(pattern: pattern)
        } catch {
            return nil
        }
    }
}
