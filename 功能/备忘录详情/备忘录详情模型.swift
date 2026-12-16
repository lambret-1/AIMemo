import Foundation
import Observation

/// 备忘录详情页的视图模型：加载详情、切换待办、添加/移除标签、删除备忘录。
@Observable
@MainActor
final class MemoDetailViewModel {
    private let repository: MemoRepository
    let memoID: UUID

    var memo: Memo?
    var isLoading: Bool
    var errorMessage: String?
    var isShowingEditor: Bool

    init(repository: MemoRepository, memoID: UUID) {
        self.repository = repository
        self.memoID = memoID
        self.memo = nil
        self.isLoading = false
        self.errorMessage = nil
        self.isShowingEditor = false
    }

    /// 已加载完成但对象缺失，且存在错误信息。
    var isNotFound: Bool {
        !isLoading && memo == nil && errorMessage != nil
    }

    /// 当前存在可编辑的备忘录。
    var canEdit: Bool {
        memo != nil
    }

    /// 重新拉取备忘录；找不到或失败均写入中文错误信息，不崩溃。
    func load() {
        isLoading = true
        defer { isLoading = false }
        do {
            if let fetched = try repository.fetchMemo(id: memoID) {
                memo = fetched
                errorMessage = nil
            } else {
                memo = nil
                errorMessage = "未找到该备忘录，可能已被删除"
            }
        } catch {
            memo = nil
            errorMessage = error.localizedDescription
        }
    }

    /// 切换待办完成状态；成功后重新加载，失败写入错误信息。
    func toggleTodo(_ todo: TodoItem) async {
        do {
            try repository.toggleTodo(todo)
            load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 为当前备忘录添加标签；成功后重新加载，空名等错误映射中文提示。
    func attachTag(named name: String) async {
        guard let memo else {
            errorMessage = "备忘录不存在，无法添加标签"
            return
        }
        do {
            _ = try repository.attachTag(named: name, to: memo)
            load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 移除当前备忘录与标签的关联（不删除标签本身）；成功后重新加载。
    func removeTag(_ tag: Tag) async {
        guard let memo else {
            errorMessage = "备忘录不存在，无法移除标签"
            return
        }
        do {
            try repository.removeTag(tag, from: memo)
            load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 删除当前备忘录；成功返回 true 并清空内存对象，失败返回 false 并写入错误信息。
    @discardableResult
    func deleteMemo() async -> Bool {
        guard let memo else {
            errorMessage = "备忘录不存在，无法删除"
            return false
        }
        do {
            try repository.deleteMemo(memo)
            self.memo = nil
            errorMessage = nil
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func clearError() {
        errorMessage = nil
    }
}
