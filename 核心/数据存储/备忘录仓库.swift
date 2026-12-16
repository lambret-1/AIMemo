import Foundation
import SwiftData

/// 备忘录及其待办、标签、附件关系的本地持久化仓库。
///
/// 所有写操作通过 `saveContext()` 统一提交：保存失败时先 `rollback()` 回滚上下文，
/// 再将底层错误映射为 `AppError.persistenceFailed`，不吞错、不崩溃。
/// 列表查询不在 `#Predicate` 中访问可选关系，排序与去重均在内存中稳健完成。
@MainActor
final class MemoRepository {

    private let modelContext: ModelContext

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }

    // MARK: - 查询

    /// 返回全部备忘录：置顶优先，其次 `updatedAt` 降序，再按 `createdAt` 降序。
    func fetchActiveMemos() throws -> [Memo] {
        let descriptor = FetchDescriptor<Memo>()
        let memos: [Memo]
        do {
            memos = try modelContext.fetch(descriptor)
        } catch {
            throw AppError.persistenceFailed(error.localizedDescription)
        }
        return memos.sorted { lhs, rhs in
            if lhs.isPinned != rhs.isPinned {
                return lhs.isPinned
            }
            if lhs.updatedAt != rhs.updatedAt {
                return lhs.updatedAt > rhs.updatedAt
            }
            return lhs.createdAt > rhs.createdAt
        }
    }

    /// 按标识查找备忘录；找不到返回 `nil`，取数失败抛 `AppError.persistenceFailed`。
    func fetchMemo(id: UUID) throws -> Memo? {
        let predicate = #Predicate<Memo> { memo in
            memo.id == id
        }
        let descriptor = FetchDescriptor<Memo>(predicate: predicate)
        do {
            let results = try modelContext.fetch(descriptor)
            return results.first
        } catch {
            throw AppError.persistenceFailed(error.localizedDescription)
        }
    }

    // MARK: - 备忘录增删改

    /// 新建备忘录。标题与正文去首尾空白；两者同时为空抛校验错误；
    /// 标题为空但正文非空时，标题存为占位文案。保存失败回滚并抛持久化错误。
    @discardableResult
    func createMemo(title: String, content: String, now: Date = Date()) throws -> Memo {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedContent = content.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedTitle.isEmpty && trimmedContent.isEmpty {
            throw AppError.validationFailed("备忘录内容不能为空")
        }
        let resolvedTitle = trimmedTitle.isEmpty ? "无标题备忘录" : trimmedTitle
        let memo = Memo(
            title: resolvedTitle,
            content: trimmedContent,
            createdAt: now,
            updatedAt: now
        )
        modelContext.insert(memo)
        try saveContext()
        return memo
    }

    /// 更新备忘录标题与正文；保留既有待办、标签与附件关系，不触碰关系数组。
    /// 保存失败回滚并抛持久化错误。
    func updateMemo(_ memo: Memo, title: String, content: String, now: Date = Date()) throws {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedContent = content.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedTitle.isEmpty && trimmedContent.isEmpty {
            throw AppError.validationFailed("备忘录内容不能为空")
        }
        memo.title = trimmedTitle.isEmpty ? "无标题备忘录" : trimmedTitle
        memo.content = trimmedContent
        memo.updatedAt = now
        try saveContext()
    }

    /// 删除备忘录；失败回滚并抛持久化错误。
    func deleteMemo(_ memo: Memo) throws {
        modelContext.delete(memo)
        try saveContext()
    }

    /// 修改置顶状态，不改变 `updatedAt`；保存失败回滚并抛持久化错误。
    func setPinned(_ memo: Memo, isPinned: Bool) throws {
        memo.isPinned = isPinned
        try saveContext()
    }

    // MARK: - 待办事项

    /// 为备忘录新增待办。标题去空白后为空抛校验错误；
    /// `order` 取当前待办最大序号加一，无既有待办时为 0；
    /// 建立双向关系并刷新备忘录更新时间，保存失败回滚并抛持久化错误。
    @discardableResult
    func addTodo(to memo: Memo, title: String) throws -> TodoItem {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedTitle.isEmpty {
            throw AppError.validationFailed("待办内容不能为空")
        }
        let existingTodos = memo.todos ?? []
        let nextOrder: Int
        if existingTodos.isEmpty {
            nextOrder = 0
        } else {
            nextOrder = (existingTodos.map(\.order).max() ?? 0) + 1
        }
        let todo = TodoItem(title: trimmedTitle, order: nextOrder)
        modelContext.insert(todo)
        todo.memo = memo
        var currentTodos = memo.todos ?? []
        if !currentTodos.contains(where: { $0.id == todo.id }) {
            currentTodos.append(todo)
        }
        memo.todos = currentTodos
        memo.updatedAt = Date()
        try saveContext()
        return todo
    }

    /// 翻转待办完成状态，刷新所属备忘录更新时间；保存失败回滚并抛持久化错误。
    func toggleTodo(_ todo: TodoItem) throws {
        todo.isCompleted.toggle()
        todo.memo?.updatedAt = Date()
        try saveContext()
    }

    /// 删除待办并从所属备忘录关系中解除关联，刷新更新时间；
    /// 保存失败回滚并抛持久化错误。
    func deleteTodo(_ todo: TodoItem) throws {
        let memo = todo.memo
        if let memo = memo,
           var currentTodos = memo.todos {
            currentTodos.removeAll { item in
                item.id == todo.id
            }
            memo.todos = currentTodos
        }
        todo.memo = nil
        modelContext.delete(todo)
        memo?.updatedAt = Date()
        try saveContext()
    }

    // MARK: - 标签

    /// 为备忘录挂载标签。名称去空白并移除所有前导 `#`；为空抛校验错误。
    /// 忽略大小写复用全局已有标签；同一备忘录不得重复添加同名标签。
    /// 挂载后刷新备忘录更新时间，保存失败回滚并抛持久化错误。
    @discardableResult
    func attachTag(named name: String, to memo: Memo, colorHex: String = "#4F7CFF") throws -> Tag {
        var cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        while cleanName.hasPrefix("#") {
            cleanName.removeFirst()
        }
        if cleanName.isEmpty {
            throw AppError.validationFailed("标签不能为空")
        }

        let memoTags = memo.tags ?? []
        if let duplicate = memoTags.first(where: { tag in
            tag.name.caseInsensitiveCompare(cleanName) == .orderedSame
        }) {
            return duplicate
        }

        let existingTags: [Tag]
        do {
            existingTags = try modelContext.fetch(FetchDescriptor<Tag>())
        } catch {
            throw AppError.persistenceFailed(error.localizedDescription)
        }

        let tag: Tag
        if let matched = existingTags.first(where: { candidate in
            candidate.name.caseInsensitiveCompare(cleanName) == .orderedSame
        }) {
            tag = matched
        } else {
            tag = Tag(name: cleanName, colorHex: colorHex)
            modelContext.insert(tag)
        }

        var currentMemoTags = memo.tags ?? []
        if !currentMemoTags.contains(where: { item in
            item.id == tag.id
        }) {
            currentMemoTags.append(tag)
        }
        memo.tags = currentMemoTags

        var currentMemos = tag.memos ?? []
        if !currentMemos.contains(where: { item in
            item.id == memo.id
        }) {
            currentMemos.append(memo)
            tag.memos = currentMemos
        }

        memo.updatedAt = Date()
        try saveContext()
        return tag
    }

    /// 仅解除备忘录与标签的关联，不删除标签本身；刷新更新时间，保存失败回滚并抛错。
    func removeTag(_ tag: Tag, from memo: Memo) throws {
        var currentMemoTags = memo.tags ?? []
        currentMemoTags.removeAll { item in
            item.id == tag.id
        }
        memo.tags = currentMemoTags

        var currentMemos = tag.memos ?? []
        currentMemos.removeAll { item in
            item.id == memo.id
        }
        tag.memos = currentMemos

        memo.updatedAt = Date()
        try saveContext()
    }

    // MARK: - 清空

    /// 删除全部备忘录、待办、标签与附件并保存。仅供测试与设置页使用；
    /// 失败回滚并抛持久化错误。
    func deleteAll() throws {
        do {
            let memos = try modelContext.fetch(FetchDescriptor<Memo>())
            memos.forEach { modelContext.delete($0) }
            let todos = try modelContext.fetch(FetchDescriptor<TodoItem>())
            todos.forEach { modelContext.delete($0) }
            let tags = try modelContext.fetch(FetchDescriptor<Tag>())
            tags.forEach { modelContext.delete($0) }
            let attachments = try modelContext.fetch(FetchDescriptor<Attachment>())
            attachments.forEach { modelContext.delete($0) }
        } catch {
            modelContext.rollback()
            throw AppError.persistenceFailed(error.localizedDescription)
        }
        try saveContext()
    }

    // MARK: - 私有辅助

    /// 提交上下文；失败时先回滚撤销未保存变更，再映射为持久化错误。
    private func saveContext() throws {
        do {
            try modelContext.save()
        } catch {
            modelContext.rollback()
            throw AppError.persistenceFailed(error.localizedDescription)
        }
    }
}
