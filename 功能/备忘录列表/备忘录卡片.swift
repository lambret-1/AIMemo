import SwiftUI
import Foundation

/// 列表中的备忘录卡片：展示标题、正文预览、更新时间、标签、待办进度与附件数量。
/// 待办按钮与置顶按钮均为独立控件，不嵌套在打开详情的按钮内部。
struct MemoCard: View {
    let memo: Memo
    let onOpen: () -> Void
    let onTogglePin: () -> Void
    let onToggleTodo: (TodoItem) -> Void
    let onDelete: () -> Void

    init(memo: Memo,
         onOpen: @escaping () -> Void,
         onTogglePin: @escaping () -> Void,
         onToggleTodo: @escaping (TodoItem) -> Void,
         onDelete: @escaping () -> Void) {
        self.memo = memo
        self.onOpen = onOpen
        self.onTogglePin = onTogglePin
        self.onToggleTodo = onToggleTodo
        self.onDelete = onDelete
    }

    private var displayedTags: [Tag] {
        Array(memo.sortedTags.prefix(3))
    }

    private var hiddenTagCount: Int {
        max(0, memo.sortedTags.count - 3)
    }

    private var displayedTodos: [TodoItem] {
        Array(memo.sortedTodos.prefix(3))
    }

    private var totalTodoCount: Int {
        memo.sortedTodos.count
    }

    private var completedTodoCount: Int {
        memo.completedTodoCount
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            openButtonContent
            todoRow
        }
        .padding(DesignTokens.Spacing.md)
        .background(DesignTokens.Colors.surface, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.large))
        .overlay(alignment: .topTrailing) { pinButton }
        .contextMenu {
            Button {
                onTogglePin()
            } label: {
                Label(memo.isPinned ? "取消置顶" : "置顶",
                      systemImage: memo.isPinned ? "pin.slash" : "pin")
            }
            Button(role: .destructive) {
                onDelete()
            } label: {
                Label("删除", systemImage: "trash")
            }
        }
    }

    private var openButtonContent: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                titleRow
                previewText
                metaRow
                if !memo.sortedTags.isEmpty {
                    tagRow
                }
            }
        }
        .buttonStyle(CardPressStyle())
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(memo.displayTitle)
    }

    private var titleRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: DesignTokens.Spacing.xs) {
            Text(memo.displayTitle)
                .font(DesignTokens.Typography.headline)
                .foregroundColor(DesignTokens.Colors.textPrimary)
                .lineLimit(2)
            Spacer(minLength: DesignTokens.Layout.minimumTapSize)
        }
    }

    private var previewText: some View {
        Text(memo.previewText)
            .font(DesignTokens.Typography.subheadline)
            .foregroundColor(DesignTokens.Colors.textSecondary)
            .lineLimit(2)
    }

    private var metaRow: some View {
        HStack(spacing: DesignTokens.Spacing.xs) {
            Text(DateFormatting.relativeString(for: memo.updatedAt))
                .font(DesignTokens.Typography.footnote)
                .foregroundColor(DesignTokens.Colors.textTertiary)
            if totalTodoCount > 0 {
                StatusBadge(text: memo.todoProgressText,
                            systemImage: "checkmark.circle",
                            tint: DesignTokens.Colors.accent)
            }
            if !memo.sortedAttachments.isEmpty {
                HStack(spacing: DesignTokens.Spacing.xxs) {
                    Image(systemName: "paperclip")
                    Text("\(memo.sortedAttachments.count)")
                }
                .font(DesignTokens.Typography.footnote)
                .foregroundColor(DesignTokens.Colors.textSecondary)
            }
            Spacer()
        }
    }

    private var tagRow: some View {
        HStack(spacing: DesignTokens.Spacing.xs) {
            ForEach(displayedTags, id: \.id) { tag in
                TagChip(name: tag.name, colorHex: tag.colorHex)
            }
            if hiddenTagCount > 0 {
                Text("+\(hiddenTagCount)")
                    .font(DesignTokens.Typography.caption)
                    .foregroundColor(DesignTokens.Colors.textSecondary)
            }
        }
    }

    @ViewBuilder
    private var todoRow: some View {
        if !displayedTodos.isEmpty {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
                ForEach(displayedTodos, id: \.id) { todo in
                    todoButton(for: todo)
                }
                if totalTodoCount > 3 {
                    Text("还有 \(totalTodoCount - 3) 条待办")
                        .font(DesignTokens.Typography.caption)
                        .foregroundColor(DesignTokens.Colors.textTertiary)
                }
            }
        }
    }

    private func todoButton(for todo: TodoItem) -> some View {
        Button {
            onToggleTodo(todo)
        } label: {
            HStack(spacing: DesignTokens.Spacing.xs) {
                Image(systemName: todo.isCompleted ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(todo.isCompleted ? DesignTokens.Colors.success : DesignTokens.Colors.textSecondary)
                Text(todo.title)
                    .font(DesignTokens.Typography.subheadline)
                    .foregroundColor(todo.isCompleted ? DesignTokens.Colors.textTertiary : DesignTokens.Colors.textPrimary)
                    .strikethrough(todo.isCompleted)
                    .lineLimit(1)
                Spacer()
            }
            .frame(minHeight: DesignTokens.Layout.minimumTapSize)
        }
        .buttonStyle(CardPressStyle())
        .accessibilityLabel(todo.title)
        .accessibilityAddTraits(todo.isCompleted ? [.isSelected] : [])
    }

    private var pinButton: some View {
        Button {
            onTogglePin()
        } label: {
            Image(systemName: memo.isPinned ? "pin.fill" : "pin")
                .foregroundColor(memo.isPinned ? DesignTokens.Colors.accent : DesignTokens.Colors.textSecondary)
                .frame(width: DesignTokens.Layout.minimumTapSize, height: DesignTokens.Layout.minimumTapSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(CardPressStyle())
        .accessibilityLabel(memo.isPinned ? "取消置顶" : "置顶备忘录")
    }
}
