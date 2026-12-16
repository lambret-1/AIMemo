import Foundation
import Observation
import SwiftData

/// 备忘录编辑页的视图模型：加载既有备忘录、本地规则整理、保存（新建或更新）。
@Observable
@MainActor
final class MemoEditorViewModel {
    private let repository: MemoRepository
    private let organizeService: any SmartOrganizeServiceProtocol
    let memoID: UUID?

    var title: String
    var content: String
    var isLoading: Bool
    var isSaving: Bool
    var isOrganizing: Bool
    var errorMessage: String?
    var organizeHint: String?

    private var hasLoaded: Bool

    init(repository: MemoRepository, organizeService: any SmartOrganizeServiceProtocol, memoID: UUID?) {
        self.repository = repository
        self.organizeService = organizeService
        self.memoID = memoID
        self.title = ""
        self.content = ""
        self.isLoading = false
        self.isSaving = false
        self.isOrganizing = false
        self.errorMessage = nil
        self.organizeHint = nil
        self.hasLoaded = false
    }

    /// 是否为新建备忘录。
    var isNew: Bool {
        memoID == nil
    }

    /// 标题或正文至少有一项非空白才允许保存。
    var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// 编辑既有备忘录时首次加载原始标题与正文；找不到或失败均写入中文错误信息。
    func loadIfNeeded() {
        guard let memoID, !hasLoaded else { return }
        hasLoaded = true
        isLoading = true
        defer { isLoading = false }
        do {
            if let memo = try repository.fetchMemo(id: memoID) {
                title = memo.title
                content = memo.content
            } else {
                errorMessage = "未找到要编辑的备忘录"
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 使用本地规则整理正文，回填标题并重构正文结构。
    func organize() async {
        guard !isOrganizing else { return }
        let trimmedContent = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedContent.isEmpty else {
            errorMessage = "请先输入需要整理的正文"
            return
        }
        isOrganizing = true
        defer { isOrganizing = false }
        do {
            let result = try await organizeService.organize(text: content)
            if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                title = result.title
            }
            var lines: [String] = [result.summary]
            if !result.todos.isEmpty {
                lines.append("")
                lines.append("待办事项：")
                lines.append(contentsOf: result.todos.map { "- \($0)" })
            }
            if !result.tags.isEmpty {
                lines.append("")
                lines.append(result.tags.map { "#\($0)" }.joined(separator: " "))
            }
            content = lines.joined(separator: "\n")
            organizeHint = "已使用\(organizeService.mode.title)整理"
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 保存备忘录：新建调用创建接口，既有调用更新接口；成功返回备忘录 ID，失败返回 nil。
    @discardableResult
    func save() async -> UUID? {
        guard !isSaving else { return nil }
        guard canSave else {
            errorMessage = "请先输入标题或正文"
            return nil
        }
        isSaving = true
        defer { isSaving = false }
        do {
            if let targetID = memoID {
                guard let existing = try repository.fetchMemo(id: targetID) else {
                    errorMessage = AppError.notFound("未找到要编辑的备忘录").localizedDescription
                    return nil
                }
                try repository.updateMemo(existing, title: title, content: content)
                errorMessage = nil
                return existing.id
            }
            let memo = try repository.createMemo(title: title, content: content)
            errorMessage = nil
            return memo.id
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func clearError() {
        errorMessage = nil
    }
}
