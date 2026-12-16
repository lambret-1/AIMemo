import Foundation
import SwiftUI

/// 应用唯一入口。
/// 启动时尝试装配根依赖：成功进入备忘录列表；失败展示启动失败界面，不崩溃。
/// 全局强调色取自设计令牌，不强制浅色模式，跟随系统深色 / 浅色外观。
@main
struct AIMemoApp: App {

    /// 装配完成的根依赖；为空表示启动进行中。
    @State private var dependencies: AppDependencies?

    /// 启动过程中捕获的错误；为空表示尚未失败。
    @State private var launchError: AppError?

    var body: some Scene {
        WindowGroup {
            rootContent
                .tint(DesignTokens.Colors.accent)
        }
    }

    @ViewBuilder
    private var rootContent: some View {
        if let dependencies {
            MemoListView(dependencies: dependencies)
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

    /// 执行依赖装配，显式捕获并映射错误，不使用强制解包或吞错。
    private func launch() {
        do {
            let resolved = try AppDependencies()
            dependencies = resolved
        } catch let error as AppError {
            launchError = error
        } catch {
            launchError = AppError.operationFailed(error.localizedDescription)
        }
    }
}
