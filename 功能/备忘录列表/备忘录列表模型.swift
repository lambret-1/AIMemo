import Foundation
import Observation
import SwiftData

/// 备忘录列表页的视图模型，承担列表加载、本地搜索、置顶、删除、待办切换与快捷新建。
@Observable
@MainActor
final class MemoListViewModel {
    private let repository: MemoRepository
    let syncService: LocalSyncService

    var memos: [Memo]
    var searchText: String
    var isLoading: Bool
    var isRefreshing: Bool
    var errorMessage: String?

    private var hasLoaded: Bool

    init(repository: MemoRepository, syncService: LocalSyncService) {
        self.repository = repository
        self.syncService = syncService
        self.memos = []
        self.searchText = ""
        self.isLoading = false
        self.isRefreshing = false
        self.errorMessage = nil
        self.hasLoaded = false
    }

    /// 按标题、正文、标签名不区分大小写本地过滤。
    var filteredMemos: [Memo] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return memos }
        let lowercasedQuery = query.lowercased()
        return memos.filter { memo in
            if memo.displayTitle.lowercased().contains(lowercasedQuery) {
                return true
            }
            if memo.content.lowercased().contains(lowercasedQuery) {
                return true
            }
            if memo.sortedTags.contains(where: { $0.name.lowercased().contains(lowercasedQuery) }) {
                return true
            }
            return false
        }
    }

    /// 仅首次进入页面时拉取数据，切回列表不重复全屏加载。
    func loadIfNeeded() async {
        guard !hasLoaded else { return }
        hasLoaded = true
        await reload()
    }

    /// 重新拉取全部备忘录；失败时保留已有列表并写入错误信息。
    func reload() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let fetched = try repository.fetchActiveMemos()
            memos = fetched
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 先触发本地同步，再刷新列表；同步失败仅展示错误，不阻断列表刷新。
    /// 同步失败信息先暂存，避免后续 reload 成功清空 errorMessage 后用户看不到失败提示。
    func refresh() async {
        isRefreshing = true
        defer { isRefreshing = false }
        var syncFailure: String?
        do {
            try await syncService.synchronize()
        } catch {
            syncFailure = error.localizedDescription
        }
        await reload()
        if let syncFailure {
            errorMessage = syncFailure
        }
    }

    /// 切换置顶状态；成功后刷新列表，失败写入错误信息。
    func togglePin(_ memo: Memo) async {
        do {
            try repository.setPinned(memo, isPinned: !memo.isPinned)
            await reload()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 删除备忘录；成功后刷新列表，失败写入错误信息。
    func delete(_ memo: Memo) async {
        do {
            try repository.deleteMemo(memo)
            await reload()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 切换待办完成状态；成功后刷新列表，失败写入错误信息。
    func toggleTodo(_ todo: TodoItem) async {
        do {
            try repository.toggleTodo(todo)
            await reload()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 快捷新建备忘录；成功后标记待同步并刷新，返回新建备忘录 ID。
    @discardableResult
    func createQuickMemo(title: String, content: String) async -> UUID? {
        do {
            let memo = try repository.createMemo(title: title, content: content)
            syncService.markPending()
            await reload()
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
