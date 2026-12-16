import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// 系统端侧模型整理服务：FoundationModels 可用时走系统模型结构化整理；
/// 模型不可用、解析失败或模型异常时静默降级到本地规则整理，不向用户抛模型错误。
@MainActor
final class SystemModelOrganizeService: SmartOrganizeServiceProtocol {

    /// 规则化兜底服务，任何降级路径均复用同一确定性实现。
    private let fallback: BasicOrganizeService

    init(fallback: BasicOrganizeService? = nil) {
        self.fallback = fallback ?? BasicOrganizeService()
    }

    /// 当前设备是否满足系统端侧模型条件：编译期存在 FoundationModels 且 iOS 26+ 且模型可用性为 available。
    static var isSystemModelAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            return SystemLanguageModel.default.availability == .available
        }
        #endif
        return false
    }

    var mode: AIOrganizeMode {
        Self.isSystemModelAvailable ? .systemModel : .ruleBased
    }

    func organize(text: String) async throws -> OrganizeResult {
        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedText.isEmpty else {
            throw AIOrganizeError.emptyInput
        }

        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            if Self.isSystemModelAvailable {
                do {
                    return try await generateWithSystemModel(text: trimmedText)
                } catch {
                    return try await fallback.organize(text: trimmedText)
                }
            }
        }
        #endif

        return try await fallback.organize(text: trimmedText)
    }

    // MARK: - 系统模型分支（仅 FoundationModels + iOS 26+ 编译进入）

    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    private func generateWithSystemModel(text: String) async throws -> OrganizeResult {
        let instructions = """
        你是备忘录整理助手。仅返回合法 JSON，不要输出 Markdown、代码块或解释文字。
        JSON 字段约定：
        - title：不超过 18 个字符的中文标题，字符串；
        - summary：正文摘要，字符串；
        - todos：待办事项字符串数组；
        - tags：标签字符串数组。
        """

        let session = LanguageModelSession(instructions: instructions)
        let response = try await session.respond(to: text)
        let json = response.content

        guard let data = json.data(using: .utf8) else {
            throw AIOrganizeError.generationFailed("模型输出无法编码为 UTF-8")
        }

        let dto = try JSONDecoder().decode(OrganizeDTO.self, from: data)
        let title = dto.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let summary = dto.summary?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !title.isEmpty else {
            throw AIOrganizeError.generationFailed("模型未返回有效标题")
        }

        return OrganizeResult(
            title: title,
            summary: summary,
            todos: dto.todos ?? [],
            tags: dto.tags ?? []
        )
    }

    /// 模型 JSON 结构化中转模型；字段均为可选，兼容模型缺字段的返回。
    private struct OrganizeDTO: Codable {
        let title: String?
        let summary: String?
        let todos: [String]?
        let tags: [String]?
    }
    #endif
}
