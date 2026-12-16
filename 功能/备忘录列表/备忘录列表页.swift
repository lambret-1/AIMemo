import SwiftUI
import Foundation

/// 备忘录根列表页：搜索、同步状态、新建、打开详情与全屏路由呈现。
struct MemoListView: View {
    let dependencies: AppDependencies

    @State private var viewModel: MemoListViewModel
    @State private var presentedRoute: AppRoute?

    init(dependencies: AppDependencies) {
        self.dependencies = dependencies
        _viewModel = State(initialValue: MemoListViewModel(
            repository: dependencies.repository,
            syncService: dependencies.syncService
        ))
    }

    private var searchQuery: String {
        viewModel.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                DesignTokens.Colors.background.ignoresSafeArea()
                content
            }
            .navigationTitle("备忘录")
            .searchable(text: $viewModel.searchText, prompt: "搜索标题、正文或标签")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    syncButton
                }
                ToolbarItem(placement: .topBarTrailing) {
                    newButton
                }
            }
            .task {
                await viewModel.loadIfNeeded()
            }
            .alert("操作失败",
                   isPresented: Binding(
                    get: { viewModel.errorMessage != nil && !viewModel.memos.isEmpty },
                    set: { presented in
                        if !presented {
                            viewModel.clearError()
                        }
                    }
                   )) {
                Button("好", role: .cancel) {
                    viewModel.clearError()
                }
            } message: {
                Text(viewModel.errorMessage ?? "未知错误")
            }
            .fullScreenCover(item: $presentedRoute) { route in
                destination(for: route)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.isLoading && viewModel.memos.isEmpty {
            LoadingStateView(message: "正在加载备忘录…")
        } else if viewModel.errorMessage != nil && viewModel.memos.isEmpty {
            ErrorStateView(
                message: viewModel.errorMessage ?? "加载失败",
                retry: {
                    Task { await viewModel.reload() }
                }
            )
        } else if viewModel.filteredMemos.isEmpty {
            emptyState
        } else {
            memoList
        }
    }

    private var memoList: some View {
        ScrollView {
            LazyVStack(spacing: DesignTokens.Spacing.sm) {
                ForEach(viewModel.filteredMemos, id: \.id) { memo in
                    MemoCard(
                        memo: memo,
                        onOpen: {
                            presentedRoute = .memoDetail(memo.id)
                        },
                        onTogglePin: {
                            Task { await viewModel.togglePin(memo) }
                        },
                        onToggleTodo: { todo in
                            Task { await viewModel.toggleTodo(todo) }
                        },
                        onDelete: {
                            Task { await viewModel.delete(memo) }
                        }
                    )
                }
            }
            .padding(.horizontal, DesignTokens.Layout.pagePadding)
            .padding(.bottom, DesignTokens.Spacing.lg)
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if searchQuery.isEmpty {
            EmptyStateView(
                title: "还没有备忘录",
                message: "点击右上角新建第一条备忘录。",
                systemImage: "note.text",
                actionTitle: "新建备忘录",
                action: {
                    presentedRoute = .memoEditor(nil)
                }
            )
        } else {
            EmptyStateView(
                title: "没有匹配结果",
                message: "换个关键词试试。",
                systemImage: "magnifyingglass"
            )
        }
    }

    private var syncButton: some View {
        let isSyncing = viewModel.syncService.status == .syncing
        return Button {
            Task { await viewModel.refresh() }
        } label: {
            HStack(spacing: DesignTokens.Spacing.xs) {
                StatusBadge(
                    text: viewModel.syncService.status.title,
                    systemImage: viewModel.syncService.status.systemImageName
                )
                if isSyncing {
                    ProgressView()
                } else {
                    Image(systemName: "arrow.triangle.2.circlepath")
                }
            }
            .frame(minWidth: DesignTokens.Layout.minimumTapSize,
                   minHeight: DesignTokens.Layout.minimumTapSize)
        }
        .disabled(isSyncing)
        .accessibilityLabel("同步备忘录")
    }

    private var newButton: some View {
        Button {
            presentedRoute = .memoEditor(nil)
        } label: {
            Image(systemName: "plus")
        }
        .accessibilityLabel("新建备忘录")
    }

    @ViewBuilder
    private func destination(for route: AppRoute) -> some View {
        switch route {
        case .memoEditor(let memoID):
            MemoEditorPage(dependencies: dependencies, memoID: memoID) { _ in
                presentedRoute = nil
                Task { await viewModel.reload() }
            }
        case .memoDetail(let id):
            MemoDetailPage(dependencies: dependencies, memoID: id) {
                presentedRoute = nil
                Task { await viewModel.reload() }
            }
        }
    }
}
