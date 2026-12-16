import Foundation
import Observation

/// 搜索页视图模型：负责关键词本地过滤、结果排序保持、错误状态与详情返回后的按需刷新。
///
/// 过滤在内存中完成，匹配标题、正文、标签名与待办标题，均不区分大小写；
/// 结果顺序沿用仓库返回的置顶优先、更新时间降序。
@Observable
@MainActor
final class SearchViewModel {

    private let repository: MemoRepository

    var query: String
    var results: [Memo]
    var isSearching: Bool
    var errorMessage: String?
    var hasSearched: Bool

    init(repository: MemoRepository) {
        self.repository = repository
        self.query = ""
        self.results = []
        self.isSearching = false
        self.errorMessage = nil
        self.hasSearched = false
    }

    /// 去除首尾空白后的关键词。
    var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 关键词是否为空（仅空白视为空）。
    var isEmptyQuery: Bool {
        trimmedQuery.isEmpty
    }

    /// 执行搜索：空关键词清空结果并退出；否则拉取全部备忘录后在内存过滤。
    /// 失败时写入中文错误信息并保留已有结果，不向外抛出。
    func search() async {
        let keyword = trimmedQuery
        guard !keyword.isEmpty else {
            results = []
            hasSearched = false
            errorMessage = nil
            return
        }

        isSearching = true
        defer { isSearching = false }

        do {
            let fetched = try repository.fetchActiveMemos()
            let lowercasedKeyword = keyword.lowercased()
            results = fetched.filter { memo in
                if memo.displayTitle.lowercased().contains(lowercasedKeyword) {
                    return true
                }
                if memo.content.lowercased().contains(lowercasedKeyword) {
                    return true
                }
                if memo.sortedTags.contains(where: { tag in
                    tag.name.lowercased().contains(lowercasedKeyword)
                }) {
                    return true
                }
                if memo.sortedTodos.contains(where: { todo in
                    todo.title.lowercased().contains(lowercasedKeyword)
                }) {
                    return true
                }
                return false
            }
            hasSearched = true
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 清空关键词、结果与全部状态。
    func clear() {
        query = ""
        results = []
        hasSearched = false
        errorMessage = nil
        isSearching = false
    }

    /// 详情返回后按需刷新：仅在已搜索且关键词非空时重新执行搜索。
    func reloadIfNeeded() async {
        if hasSearched && !trimmedQuery.isEmpty {
            await search()
        }
    }
}
