import SwiftUI
import Foundation

/// 搜索页：关键词防抖搜索，展示标题 / 正文 / 标签 / 待办的本地匹配结果。
/// 详情通过 `fullScreenCover` 以独立页面承载，不共用根导航栈。
struct SearchPage: View {

    private let dependencies: AppDependencies

    @State private var viewModel: SearchViewModel
    @State private var presentedRoute: AppRoute?

    /// 关键词防抖时长（纳秒）：250 毫秒。
    private let debounceNanoseconds: UInt64 = 250_000_000

    init(dependencies: AppDependencies) {
        self.dependencies = dependencies
        _viewModel = State(initialValue: SearchViewModel(repository: dependencies.repository))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                DesignTokens.Colors.background.ignoresSafeArea()
                content
            }
            .navigationTitle("搜索")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $viewModel.query, prompt: "搜索标题、正文、标签或待办")
            .task(id: viewModel.query) {
                await debouncedSearch()
            }
            .onSubmit(of: .search) {
                Task { await viewModel.search() }
            }
            .alert("操作失败",
                   isPresented: Binding(
                    get: { viewModel.errorMessage != nil && !viewModel.results.isEmpty },
                    set: { presented in
                        if !presented {
                            viewModel.errorMessage = nil
                        }
                    }
                   )) {
                Button("好", role: .cancel) {
                    viewModel.errorMessage = nil
                }
            } message: {
                Text(viewModel.errorMessage ?? "未知错误")
            }
            .fullScreenCover(item: $presentedRoute) { route in
                destination(for: route)
            }
        }
    }

    // MARK: - 内容状态

    @ViewBuilder
    private var content: some View {
        if viewModel.isEmptyQuery {
            EmptyStateView(
                title: "搜索备忘录",
                message: "输入关键词，查找标题、正文、标签或待办事项。",
                systemImage: "magnifyingglass"
            )
        } else if viewModel.isSearching && viewModel.results.isEmpty {
            LoadingStateView(message: "正在搜索…")
        } else if viewModel.errorMessage != nil && viewModel.results.isEmpty {
            ErrorStateView(
                message: viewModel.errorMessage ?? "未知错误",
                retry: { Task { await viewModel.search() } }
            )
        } else if viewModel.hasSearched && viewModel.results.isEmpty {
            EmptyStateView(
                title: "没有找到相关备忘录",
                message: "换个关键词试试。",
                systemImage: "doc.text.magnifyingglass"
            )
        } else {
            resultsList
        }
    }

    private var resultsList: some View {
        ScrollView {
            LazyVStack(spacing: DesignTokens.Spacing.sm) {
                ForEach(viewModel.results, id: \.id) { memo in
                    SearchResultRow(memo: memo) {
                        presentedRoute = .memoDetail(memo.id)
                    }
                }
            }
            .padding(DesignTokens.Layout.pagePadding)
            .padding(.bottom, DesignTokens.Spacing.lg)
        }
    }

    // MARK: - 防抖

    private func debouncedSearch() async {
        do {
            try await Task.sleep(nanoseconds: debounceNanoseconds)
        } catch {
            return
        }
        await viewModel.search()
    }

    // MARK: - 全屏路由

    @ViewBuilder
    private func destination(for route: AppRoute) -> some View {
        switch route {
        case .memoDetail(let memoID):
            MemoDetailPage(dependencies: dependencies, memoID: memoID) {
                presentedRoute = nil
                Task { await viewModel.reloadIfNeeded() }
            }
        case .memoEditor:
            // 搜索页不承载编辑路由；该分支仅为路由枚举完备性防御，不可达。
            EmptyView()
        }
    }
}

// MARK: - 结果行

/// 单条搜索结果行：整行为单个可点击按钮，内部不嵌套按钮。
private struct SearchResultRow: View {

    let memo: Memo
    let onOpen: () -> Void

    private var visibleTags: [Tag] {
        Array(memo.sortedTags.prefix(3))
    }

    private var overflowTagCount: Int {
        max(0, memo.sortedTags.count - visibleTags.count)
    }

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                HStack(alignment: .firstTextBaseline) {
                    Text(memo.displayTitle)
                        .font(DesignTokens.Typography.headline)
                        .foregroundColor(DesignTokens.Colors.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: DesignTokens.Spacing.xs)
                    Text(DateFormatting.relativeString(for: memo.updatedAt))
                        .font(DesignTokens.Typography.caption)
                        .foregroundColor(DesignTokens.Colors.textTertiary)
                }

                Text(memo.previewText)
                    .font(DesignTokens.Typography.subheadline)
                    .foregroundColor(DesignTokens.Colors.textSecondary)
                    .lineLimit(2)

                if !memo.sortedTags.isEmpty || !memo.sortedTodos.isEmpty {
                    HStack(spacing: DesignTokens.Spacing.xs) {
                        if !visibleTags.isEmpty {
                            HStack(spacing: DesignTokens.Spacing.xxs) {
                                ForEach(visibleTags, id: \.id) { tag in
                                    TagChip(name: tag.name, colorHex: tag.colorHex)
                                }
                                if overflowTagCount > 0 {
                                    Text("+\(overflowTagCount)")
                                        .font(DesignTokens.Typography.caption)
                                        .foregroundColor(DesignTokens.Colors.textSecondary)
                                }
                            }
                        }

                        if !memo.sortedTodos.isEmpty {
                            Text(memo.todoProgressText)
                                .font(DesignTokens.Typography.caption)
                                .foregroundColor(DesignTokens.Colors.textSecondary)
                        }
                    }
                }
            }
            .padding(DesignTokens.Spacing.md)
            .frame(minHeight: DesignTokens.Layout.cardMinHeight, alignment: .topLeading)
            .background(DesignTokens.Colors.surface)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.medium))
        }
        .buttonStyle(CardPressStyle())
        .accessibilityLabel(memo.displayTitle)
    }
}
