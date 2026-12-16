import SwiftUI
import Foundation

/// 独立全屏备忘录详情页：展示标题、元信息、标签、正文、待办与附件，可进入编辑或删除。
/// 返回时同时通知 onClose 与 dismiss，避免列表未刷新的死页面。
struct MemoDetailPage: View {
    let dependencies: AppDependencies
    let memoID: UUID
    let onClose: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var model: MemoDetailViewModel
    @State private var isShowingTagInput = false
    @State private var newTagName = ""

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
        _model = State(initialValue: MemoDetailViewModel(
            repository: dependencies.repository,
            memoID: memoID
        ))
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
                        model.isShowingEditor = true
                    } label: {
                        Image(systemName: "pencil")
                    }
                    .accessibilityLabel("编辑备忘录")
                    .disabled(!model.canEdit)
                }
            }
            .edgeSwipeBack {
                close()
            }
            .task {
                model.load()
            }
            .alert("操作失败",
                   isPresented: Binding(
                    get: { model.memo != nil && model.errorMessage != nil },
                    set: { presented in
                        if !presented {
                            model.clearError()
                        }
                    }
                   )) {
                Button("好", role: .cancel) {
                    model.clearError()
                }
            } message: {
                Text(model.errorMessage ?? "未知错误")
            }
            .alert("添加标签", isPresented: $isShowingTagInput) {
                TextField("标签名称", text: $newTagName)
                Button("取消", role: .cancel) {
                    newTagName = ""
                }
                Button("添加") {
                    let name = newTagName
                    newTagName = ""
                    Task { await model.attachTag(named: name) }
                }
            } message: {
                Text("输入新标签名称，自动去除前导 #。")
            }
            .fullScreenCover(isPresented: $model.isShowingEditor) {
                MemoEditorPage(dependencies: dependencies, memoID: memoID) { _ in
                    model.load()
                }
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if model.isLoading {
            LoadingStateView(message: "正在加载备忘录…")
        } else if model.isNotFound {
            ErrorStateView(
                message: model.errorMessage ?? "未找到该备忘录",
                retry: { model.load() }
            )
        } else if let memo = model.memo {
            detailContent(memo)
        } else {
            ErrorStateView(
                message: model.errorMessage ?? "加载失败",
                retry: { model.load() }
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
                tagSection(memo)
                contentSection(memo)
                todoSection(memo)
                attachmentSection(memo)
                deleteButton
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

    private func tagSection(_ memo: Memo) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            HStack {
                Text("标签")
                    .font(DesignTokens.Typography.headline)
                    .foregroundColor(DesignTokens.Colors.textPrimary)
                Spacer()
                Button {
                    isShowingTagInput = true
                } label: {
                    HStack(spacing: DesignTokens.Spacing.xxs) {
                        Image(systemName: "plus")
                        Text("添加标签")
                    }
                }
                .buttonStyle(.bordered)
                .disabled(!model.canEdit)
            }
            if memo.sortedTags.isEmpty {
                Text("暂无标签")
                    .font(DesignTokens.Typography.subheadline)
                    .foregroundColor(DesignTokens.Colors.textTertiary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: DesignTokens.Spacing.xs) {
                        ForEach(memo.sortedTags, id: \.id) { tag in
                            TagChip(name: tag.name, colorHex: tag.colorHex)
                                .contextMenu {
                                    Button(role: .destructive) {
                                        Task { await model.removeTag(tag) }
                                    } label: {
                                        Label("移除标签", systemImage: "tag.slash")
                                    }
                                }
                        }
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
            Task { await model.toggleTodo(todo) }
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

    private var deleteButton: some View {
        Button(role: .destructive) {
            Task {
                if await model.deleteMemo() {
                    close()
                }
            }
        } label: {
            Text("删除备忘录")
                .frame(minHeight: DesignTokens.Layout.minimumTapSize)
        }
        .buttonStyle(.bordered)
        .disabled(!model.canEdit)
    }

    private func close() {
        onClose()
        dismiss()
    }
}
