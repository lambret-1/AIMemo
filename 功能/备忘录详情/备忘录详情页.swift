import SwiftUI
import Foundation

/// 独立全屏备忘录详情页：展示标题、元信息、标签、正文、待办与附件，可进入编辑。
/// 返回时同时通知 onClose 与 dismiss，避免列表未刷新的死页面。
struct MemoDetailPage: View {
    private let dependencies: AppDependencies
    private let memoID: UUID
    private let onClose: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var memo: Memo?
    @State private var isLoading: Bool = false
    @State private var errorMessage: String?
    @State private var isShowingEditor: Bool = false

    private let byteFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter
    }()

    init(dependencies: AppDependencies,
         memoID: UUID,
         onClose: @escaping () -> Void) {
        self.dependencies = dependencies
        self.memoID = memoID
        self.onClose = onClose
    }

    var body: some View {
        NavigationStack {
            ZStack {
                DesignTokens.Colors.background.ignoresSafeArea()
                content
            }
            .navigationTitle("备忘录详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        close()
                    } label: {
                        HStack(spacing: DesignTokens.Spacing.xxs) {
                            Image(systemName: "chevron.left")
                            Text("返回")
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isShowingEditor = true
                    } label: {
                        Image(systemName: "pencil")
                    }
                    .accessibilityLabel("编辑备忘录")
                }
            }
            .edgeSwipeBack {
                close()
            }
            .task {
                load()
            }
            .alert("操作失败",
                   isPresented: Binding(
                    get: { memo != nil && errorMessage != nil },
                    set: { presented in
                        if !presented {
                            errorMessage = nil
                        }
                    }
                   )) {
                Button("好", role: .cancel) {
                    errorMessage = nil
                }
            } message: {
                Text(errorMessage ?? "未知错误")
            }
            .fullScreenCover(isPresented: $isShowingEditor) {
                MemoEditorPage(dependencies: dependencies, memoID: memoID) { _ in
                    load()
                }
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if isLoading {
            LoadingStateView(message: "正在加载备忘录…")
        } else if let memo {
            detailContent(memo)
        } else {
            ErrorStateView(
                message: errorMessage ?? "加载失败",
                retry: { load() }
            )
        }
    }

    private func detailContent(_ memo: Memo) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                Text(memo.displayTitle)
                    .font(DesignTokens.Typography.title)
                    .foregroundColor(DesignTokens.Colors.textPrimary)
                metaRow(memo)
                tagRow(memo)
                contentSection(memo)
                todoSection(memo)
                attachmentSection(memo)
            }
            .padding(.horizontal, DesignTokens.Layout.pagePadding)
            .padding(.vertical, DesignTokens.Spacing.md)
        }
    }

    private func metaRow(_ memo: Memo) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
            Text("创建于 \(DateFormatting.fullString(for: memo.createdAt))")
            Text("更新于 \(DateFormatting.relativeString(for: memo.updatedAt))")
        }
        .font(DesignTokens.Typography.footnote)
        .foregroundColor(DesignTokens.Colors.textSecondary)
    }

    @ViewBuilder
    private func tagRow(_ memo: Memo) -> some View {
        if !memo.sortedTags.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DesignTokens.Spacing.xs) {
                    ForEach(memo.sortedTags, id: \.id) { tag in
                        TagChip(name: tag.name, colorHex: tag.colorHex)
                    }
                }
            }
        }
    }

    private func contentSection(_ memo: Memo) -> some View {
        let trimmed = memo.content.trimmingCharacters(in: .whitespacesAndNewlines)
        return Group {
            if trimmed.isEmpty {
                Text("暂无正文")
                    .font(DesignTokens.Typography.body)
                    .foregroundColor(DesignTokens.Colors.textTertiary)
            } else {
                Text(memo.content)
                    .font(DesignTokens.Typography.body)
                    .foregroundColor(DesignTokens.Colors.textPrimary)
                    .textSelection(.enabled)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func todoSection(_ memo: Memo) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            HStack {
                Text("待办事项")
                    .font(DesignTokens.Typography.headline)
                    .foregroundColor(DesignTokens.Colors.textPrimary)
                Spacer()
                if !memo.sortedTodos.isEmpty {
                    Text(memo.todoProgressText)
                        .font(DesignTokens.Typography.footnote)
                        .foregroundColor(DesignTokens.Colors.textSecondary)
                }
            }
            if memo.sortedTodos.isEmpty {
                Text("暂无待办事项")
                    .font(DesignTokens.Typography.subheadline)
                    .foregroundColor(DesignTokens.Colors.textTertiary)
            } else {
                ForEach(memo.sortedTodos, id: \.id) { todo in
                    todoButton(for: todo)
                }
            }
        }
    }

    private func todoButton(for todo: TodoItem) -> some View {
        Button {
            Task { await toggleTodo(todo) }
        } label: {
            HStack(spacing: DesignTokens.Spacing.xs) {
                Image(systemName: todo.isCompleted ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(todo.isCompleted ? DesignTokens.Colors.success : DesignTokens.Colors.textSecondary)
                Text(todo.title)
                    .font(DesignTokens.Typography.body)
                    .foregroundColor(todo.isCompleted ? DesignTokens.Colors.textTertiary : DesignTokens.Colors.textPrimary)
                    .strikethrough(todo.isCompleted)
                    .lineLimit(2)
                Spacer()
            }
            .frame(minHeight: DesignTokens.Layout.minimumTapSize)
        }
        .buttonStyle(CardPressStyle())
        .accessibilityLabel(todo.title)
    }

    @ViewBuilder
    private func attachmentSection(_ memo: Memo) -> some View {
        if !memo.sortedAttachments.isEmpty {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                Text("附件")
                    .font(DesignTokens.Typography.headline)
                    .foregroundColor(DesignTokens.Colors.textPrimary)
                ForEach(memo.sortedAttachments, id: \.id) { attachment in
                    HStack(spacing: DesignTokens.Spacing.xs) {
                        Image(systemName: attachment.kind.systemImageName)
                            .foregroundColor(DesignTokens.Colors.accent)
                        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
                            Text(attachment.fileName)
                                .font(DesignTokens.Typography.subheadline)
                                .foregroundColor(DesignTokens.Colors.textPrimary)
                            Text(byteFormatter.string(fromByteCount: Int64(attachment.byteSize)))
                                .font(DesignTokens.Typography.caption)
                                .foregroundColor(DesignTokens.Colors.textSecondary)
                        }
                        Spacer()
                    }
                    .frame(minHeight: DesignTokens.Layout.minimumTapSize)
                }
            }
        }
    }

    private func load() {
        isLoading = true
        defer { isLoading = false }
        do {
            if let fetched = try dependencies.repository.fetchMemo(id: memoID) {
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

    private func toggleTodo(_ todo: TodoItem) async {
        do {
            try dependencies.repository.toggleTodo(todo)
            load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func close() {
        onClose()
        dismiss()
    }
}
