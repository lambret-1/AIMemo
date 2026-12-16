import Foundation
import SwiftUI

/// 应用唯一入口。
/// 启动时尝试装配根依赖：成功进入三 Tab 主页；失败展示启动失败界面，不崩溃。
/// 全局强调色取自设计令牌，不强制浅色模式，跟随系统深色 / 浅色外观。
@main
struct AIMemoApp: App {

    /// 装配完成的根依赖；为空表示启动进行中。
    @State private var dependencies: AppDependencies?

    /// 启动过程中捕获的错误；为空表示尚未失败。
    @State private var launchError: AppError?

    /// 当前选中的顶级标签页。
    @State private var selectedTab: AppTab = .memos

    var body: some Scene {
        WindowGroup {
            rootContent
                .tint(DesignTokens.Colors.accent)
        }
    }

    @ViewBuilder
    private var rootContent: some View {
        if let dependencies {
            mainTabView(dependencies: dependencies)
        } else if let launchError {
            ErrorStateView(
                title: "启动失败",
                message: launchError.localizedDescription,
                retryTitle: "知道了",
                retry: nil
            )
        } else {
            LoadingStateView(message: "正在启动…")
                .onAppear { launch() }
        }
    }

    /// 三 Tab 根视图：备忘录 / 搜索 / 设置，各自为独立导航页面；进入时启动同步监视器，退出时停止。
    private func mainTabView(dependencies: AppDependencies) -> some View {
        TabView(selection: $selectedTab) {
            MemoListView(dependencies: dependencies)
                .tabItem {
                    Label(AppTab.memos.title, systemImage: AppTab.memos.systemImageName)
                }
                .tag(AppTab.memos)

            SearchPage(dependencies: dependencies)
                .tabItem {
                    Label(AppTab.search.title, systemImage: AppTab.search.systemImageName)
                }
                .tag(AppTab.search)

            SettingsPage(dependencies: dependencies)
                .tabItem {
                    Label(AppTab.settings.title, systemImage: AppTab.settings.systemImageName)
                }
                .tag(AppTab.settings)
        }
        .task {
            dependencies.syncMonitor.start()
        }
        .onDisappear {
            dependencies.syncMonitor.stop()
        }
    }

    /// 执行依赖装配：界面测试参数使用内存容器，其余使用持久化容器；显式捕获并映射错误。
    private func launch() {
        do {
            let resolved: AppDependencies
            if ProcessInfo.processInfo.arguments.contains("-uiTesting") {
                resolved = try AppDependencies(inMemory: true)
            } else {
                resolved = try AppDependencies()
            }
            dependencies = resolved
        } catch let error as AppError {
            launchError = error
        } catch {
            launchError = AppError.operationFailed(error.localizedDescription)
        }
    }
}
