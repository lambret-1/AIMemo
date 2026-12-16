import XCTest
import SwiftData
@testable import AIMemo

@MainActor
final class AIMemoCoreTests: XCTestCase {
    private func makeRepository() throws -> (ModelContainer, MemoRepository) {
        let container = try DataContainer.makeInMemory()
        let repository = MemoRepository(modelContext: container.mainContext)
        return (container, repository)
    }

    func testCreateUpdatePinAndFetchSorting() throws {
        let (_, repository) = try makeRepository()
        let earlier = Date(timeIntervalSince1970: 1_700_000_000)
        let later = earlier.addingTimeInterval(60)

        let first = try repository.createMemo(title: "  第一条  ", content: "  正文一  ", now: earlier)
        XCTAssertEqual(first.title, "第一条")
        XCTAssertEqual(first.content, "正文一")

        let second = try repository.createMemo(title: "   ", content: "仅正文", now: later)
        XCTAssertEqual(second.title, "无标题备忘录")
        XCTAssertEqual(second.displayTitle, "无标题备忘录")

        try repository.setPinned(first, isPinned: true)
        let memos = try repository.fetchActiveMemos()
        XCTAssertEqual(memos.map(\.id), [first.id, second.id])

        try repository.updateMemo(first, title: "已更新", content: "新正文", now: later.addingTimeInterval(60))
        XCTAssertEqual(first.title, "已更新")
        XCTAssertEqual(first.content, "新正文")
        XCTAssertEqual(try repository.fetchMemo(id: first.id)?.id, first.id)
        XCTAssertNil(try repository.fetchMemo(id: UUID()))

        XCTAssertThrowsError(try repository.createMemo(title: "  ", content: "\n")) { error in
            XCTAssertEqual(error as? AppError, .validationFailed("备忘录内容不能为空"))
        }
    }

    func testTodoAndTagLifecycle() throws {
        let (container, repository) = try makeRepository()
        let memo = try repository.createMemo(title: "计划", content: "内容")

        let firstTodo = try repository.addTodo(to: memo, title: " 写测试 ")
        XCTAssertEqual(firstTodo.title, "写测试")
        let secondTodo = try repository.addTodo(to: memo, title: "跑构建")
        XCTAssertEqual(secondTodo.order, 1)

        try repository.toggleTodo(firstTodo)
        XCTAssertTrue(firstTodo.isCompleted)
        XCTAssertEqual(memo.completedTodoCount, 1)
        XCTAssertEqual(memo.todoProgressText, "1/2")

        let tag1 = try repository.attachTag(named: "#工作", to: memo)
        let tag2 = try repository.attachTag(named: "工作", to: memo)
        XCTAssertEqual(tag1.id, tag2.id)
        XCTAssertEqual(tag1.name, "工作")
        XCTAssertEqual(memo.sortedTags.count, 1)

        try repository.removeTag(tag1, from: memo)
        XCTAssertEqual(memo.sortedTags.count, 0)
        let fetchedTags = try container.mainContext.fetch(FetchDescriptor<Tag>())
        XCTAssertEqual(fetchedTags.count, 1)

        try repository.deleteTodo(secondTodo)
        XCTAssertEqual(memo.sortedTodos.count, 1)

        try repository.deleteMemo(memo)
        XCTAssertTrue(try repository.fetchActiveMemos().isEmpty)
    }

    func testBasicOrganizeService() async throws {
        let service = BasicOrganizeService()
        XCTAssertEqual(service.mode, .ruleBased)

        let result = try await service.organize(
            text: "周末计划\n- 买菜 #生活\n- [x] 写周报\n1. 跑步 #健康  "
        )
        XCTAssertEqual(result.title, "周末计划")
        XCTAssertEqual(result.todos, ["买菜", "写周报", "跑步"])
        XCTAssertTrue(result.tags.contains("生活"))
        XCTAssertTrue(result.tags.contains("健康"))
        XCTAssertTrue(result.tags.contains("待办"))
        XCTAssertFalse(result.summary.isEmpty)

        do {
            _ = try await service.organize(text: "  \n ")
            XCTFail("空输入应抛出 AIOrganizeError.emptyInput")
        } catch let error as AIOrganizeError {
            XCTAssertEqual(error, .emptyInput)
        }
    }

    func testLocalSyncService() async throws {
        let service = LocalSyncService(simulatedDelayNanoseconds: 0)
        XCTAssertEqual(service.status, .idle)
        XCTAssertNil(service.lastSyncedAt)

        service.markPending()
        XCTAssertEqual(service.pendingChangeCount, 1)
        XCTAssertEqual(service.status, .idle)

        try await service.synchronize()
        XCTAssertEqual(service.pendingChangeCount, 0)
        guard case .synced(let syncedAt) = service.status else {
            XCTFail("同步完成后状态应为 synced")
            return
        }
        XCTAssertNotNil(service.lastSyncedAt)
        XCTAssertLessThan(abs(syncedAt.timeIntervalSinceNow), 5)
    }

    func testDateFormatting() {
        let calendar = Calendar.current
        let now = Date()

        XCTAssertTrue(DateFormatting.relativeString(for: now, relativeTo: now).hasPrefix("今天"))
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now) {
            XCTAssertTrue(DateFormatting.relativeString(for: yesterday, relativeTo: now).hasPrefix("昨天"))
        } else {
            XCTFail("无法构造昨天日期")
        }

        let components = DateComponents(calendar: calendar, year: 2020, month: 1, day: 2, hour: 3, minute: 4)
        if let previousYear = calendar.date(from: components) {
            XCTAssertTrue(DateFormatting.fullString(for: previousYear).hasPrefix("2020年01月02日"))
            XCTAssertEqual(
                DateFormatting.relativeString(for: previousYear, relativeTo: now),
                "2020年01月02日"
            )
        } else {
            XCTFail("无法构造跨年日期")
        }
    }

    func testAppDependenciesPreview() throws {
        let dependencies = try AppDependencies(inMemory: true)
        XCTAssertEqual(dependencies.organizeService.mode, .ruleBased)
        XCTAssertEqual(
            dependencies.aiCapabilityDescription,
            AICapabilityDetector.description(for: dependencies.aiCapability)
        )
        XCTAssertNotNil(dependencies.modelContainer.mainContext)
    }
}