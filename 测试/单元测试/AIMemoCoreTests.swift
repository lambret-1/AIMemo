import XCTest
import SwiftData
@testable import AIMemo

@MainActor
final class AIMemoCoreTests: XCTestCase {
    /// 测试期间强引用 SwiftData 容器，避免仓库上下文仍在使用时容器被提前释放。
    private var retainedContainers: [ModelContainer] = []

    private func makeRepository() throws -> (ModelContainer, MemoRepository) {
        let container = try DataContainer.makeInMemory()
        retainedContainers.append(container)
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
        XCTAssertEqual(result.todos, ["买菜 #生活", "写周报", "跑步 #健康"])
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

    func testSystemModelOrganizeServiceFallsBackToRules() async throws {
        let service = SystemModelOrganizeService()
        XCTAssertTrue(service.mode == .systemModel || service.mode == .ruleBased)
        let result = try await service.organize(text: "购物清单\n- 牛奶 #生活\n- 面包")
        XCTAssertEqual(result.title, "购物清单")
        XCTAssertEqual(result.todos, ["牛奶 #生活", "面包"])
        XCTAssertTrue(result.tags.contains("生活"))
        XCTAssertTrue(result.tags.contains("待办"))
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

    func testCloudSyncServiceFallsBackToLocalWithoutEntitlement() async throws {
        let local = LocalSyncService(simulatedDelayNanoseconds: 0)
        let service = CloudSyncService(localService: local, cloudKitEnabled: false)
        XCTAssertEqual(service.status, .idle)
        XCTAssertFalse(service.backendState.isCloudAvailable)
        if case .localFallback(let reason) = service.backendState {
            XCTAssertFalse(reason.isEmpty)
        } else {
            XCTFail("关闭 CloudKit 时应处于本地降级状态")
        }

        service.markPending()
        XCTAssertEqual(service.pendingChangeCount, 1)
        try await service.synchronize()
        guard case .synced = service.status else {
            XCTFail("本地降级同步应成功")
            return
        }
        XCTAssertEqual(service.pendingChangeCount, 0)
        XCTAssertNotNil(service.lastSyncedAt)
    }

    func testSyncMonitorStartStopAndSynchronize() async throws {
        let service = CloudSyncService(
            localService: LocalSyncService(simulatedDelayNanoseconds: 0),
            cloudKitEnabled: false
        )
        let monitor = SyncMonitor(syncService: service, intervalNanoseconds: 60_000_000_000)
        XCTAssertFalse(monitor.isMonitoring)

        monitor.start()
        XCTAssertTrue(monitor.isMonitoring)
        monitor.start()
        monitor.stop()
        XCTAssertFalse(monitor.isMonitoring)

        monitor.markPending()
        XCTAssertEqual(monitor.pendingChangeCount, 1)
        await monitor.synchronizeNow()
        XCTAssertNil(monitor.lastError)
        XCTAssertEqual(monitor.status, service.status)
        XCTAssertEqual(monitor.pendingChangeCount, 0)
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

    func testSearchViewModelFiltersAndClears() async throws {
        let (_, repository) = try makeRepository()
        let coffee = try repository.createMemo(title: "咖啡采购", content: "周五买咖啡豆")
        _ = try repository.attachTag(named: "生活", to: coffee)
        let plan = try repository.createMemo(title: "项目计划", content: "完成发布")
        _ = try repository.addTodo(to: plan, title: "补充回归测试")

        let viewModel = SearchViewModel(repository: repository)
        await viewModel.search()
        XCTAssertTrue(viewModel.results.isEmpty)
        XCTAssertFalse(viewModel.hasSearched)

        viewModel.query = "  咖啡  "
        await viewModel.search()
        XCTAssertTrue(viewModel.hasSearched)
        XCTAssertEqual(viewModel.results.map(\.id), [coffee.id])
        XCTAssertNil(viewModel.errorMessage)

        viewModel.query = "回归测试"
        await viewModel.search()
        XCTAssertEqual(viewModel.results.map(\.id), [plan.id])

        viewModel.query = "生活"
        await viewModel.search()
        XCTAssertEqual(viewModel.results.map(\.id), [coffee.id])

        viewModel.clear()
        XCTAssertEqual(viewModel.query, "")
        XCTAssertTrue(viewModel.results.isEmpty)
        XCTAssertFalse(viewModel.hasSearched)
    }

    func testSettingsViewModelSyncAndClearAllData() async throws {
        let dependencies = try AppDependencies(inMemory: true)
        _ = try dependencies.repository.createMemo(title: "待清空", content: "内容")
        let viewModel = SettingsViewModel(dependencies: dependencies)
        XCTAssertEqual(viewModel.appName, "AI备忘录")
        XCTAssertFalse(viewModel.fullVersion.isEmpty)

        await viewModel.synchronize()
        XCTAssertNil(viewModel.errorMessage)
        guard case .synced = viewModel.syncStatus else {
            XCTFail("设置页同步后应显示已同步")
            return
        }

        await viewModel.clearAllData()
        XCTAssertNil(viewModel.errorMessage)
        XCTAssertNotNil(viewModel.infoMessage)
        XCTAssertTrue(try dependencies.repository.fetchActiveMemos().isEmpty)
    }

    func testSpeechTranscriptionMissingFileHandling() async throws {
        let service = SpeechTranscriptionService()
        let missingURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("missing-\(UUID().uuidString).m4a")
        do {
            _ = try await service.transcribe(audioFileURL: missingURL, localeIdentifier: "zh-CN")
            XCTFail("不存在的音频文件不应转写成功")
        } catch let error as SpeechTranscriptionError {
            if service.capability.isAvailable {
                XCTAssertEqual(error, .emptyAudio)
            } else {
                guard case .unavailable = error else {
                    XCTFail("能力不可用时应抛出 unavailable，实际为 \(error)")
                    return
                }
            }
        }
    }

    func testVoiceRecorderModelInitialStateAndCleanup() {
        let speechService = SpeechTranscriptionService()
        let model = VoiceRecorderModel(speechService: speechService)
        XCTAssertFalse(model.isRecording)
        XCTAssertFalse(model.isTranscribing)
        XCTAssertEqual(model.transcript, "")
        XCTAssertNil(model.errorMessage)
        model.cleanup()
        XCTAssertFalse(model.isRecording)
    }

    func testMemoDetailViewModelLifecycle() async throws {
        let (_, repository) = try makeRepository()
        let memo = try repository.createMemo(title: "详情", content: "正文")
        let todo = try repository.addTodo(to: memo, title: "核对详情")
        let viewModel = MemoDetailViewModel(repository: repository, memoID: memo.id)

        viewModel.load()
        XCTAssertEqual(viewModel.memo?.id, memo.id)
        XCTAssertFalse(viewModel.isLoading)
        XCTAssertFalse(viewModel.isNotFound)
        XCTAssertTrue(viewModel.canEdit)

        await viewModel.toggleTodo(todo)
        XCTAssertEqual(viewModel.memo?.completedTodoCount, 1)

        await viewModel.attachTag(named: "工作")
        XCTAssertEqual(viewModel.memo?.sortedTags.count, 1)
        if let tag = viewModel.memo?.sortedTags.first {
            await viewModel.removeTag(tag)
        }
        XCTAssertEqual(viewModel.memo?.sortedTags.count, 0)

        let missing = MemoDetailViewModel(repository: repository, memoID: UUID())
        missing.load()
        XCTAssertTrue(missing.isNotFound)
        XCTAssertFalse(missing.canEdit)
    }

    func testAppTabs() {
        XCTAssertEqual(AppTab.allCases.map(\.title), ["备忘录", "搜索", "设置"])
        XCTAssertEqual(AppTab.allCases.map(\.systemImageName), ["note.text", "magnifyingglass", "gearshape"])
    }

    func testAppDependenciesPreview() throws {
        let dependencies = try AppDependencies(inMemory: true)
        XCTAssertTrue(dependencies.organizeService.mode == .ruleBased || dependencies.organizeService.mode == .systemModel)
        XCTAssertEqual(
            dependencies.aiCapabilityDescription,
            AICapabilityDetector.description(for: dependencies.aiCapability)
        )
        XCTAssertNotNil(dependencies.modelContainer.mainContext)
        XCTAssertFalse(dependencies.syncService.backendState.isCloudAvailable)
    }
}