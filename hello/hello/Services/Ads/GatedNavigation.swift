//
//  GatedNavigation.swift
//  hello
//
//  受控导航组件：Push 走 AdStepGate；返回键同样计步，广告完成后再 dismiss。
//  二级页通过 UIKit `hidesBottomBarWhenPushed` 隐藏 TabBar；根页出现时恢复显示。
//

import SwiftUI
import UIKit

/// 替代 NavigationLink：先过步进门禁，再进入目标页
struct GatedNavigationLink<Destination: View, Label: View>: View {
    @State private var isActive = false
    private let destination: () -> Destination
    private let label: () -> Label

    init(
        @ViewBuilder destination: @escaping () -> Destination,
        @ViewBuilder label: @escaping () -> Label
    ) {
        self.destination = destination
        self.label = label
    }

    var body: some View {
        Button {
            AdStepGate.shared.performNavigationStep {
                isActive = true
            }
        } label: {
            label()
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .navigationDestination(isPresented: $isActive) {
            destination()
                .gatedDismissBack()
        }
    }
}

/// 隐藏系统返回，改用计步返回；二级页 hidesBottomBarWhenPushed
struct GatedDismissBackModifier: ViewModifier {
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        content
            .navigationBarBackButtonHidden(true)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        AdStepGate.shared.performNavigationStep {
                            dismiss()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.backward")
                                .fontWeight(.semibold)
                            Text(L10n.tr("common.back"))
                        }
                    }
                }
            }
            .background(SecondaryPageUIKitBridge())
    }
}

extension View {
    func gatedDismissBack() -> some View {
        modifier(GatedDismissBackModifier())
    }

    /// Tab 根页挂上：每次出现强制把 TabBar 设回可见（修复 pop 后不显示）
    func restoreTabBarOnAppear() -> some View {
        background(RootTabBarRestorer())
    }
}

// MARK: - TabBar 显示/隐藏工具

enum TabBarVisibility {
    @MainActor
    static func setHidden(_ hidden: Bool) {
        guard let tab = resolveTabBarController() else { return }
        tab.tabBar.isHidden = hidden
        // 部分系统版本还吃 isHidden 之外的 alpha/transform，一并复位
        if !hidden {
            tab.tabBar.alpha = 1
            tab.tabBar.isUserInteractionEnabled = true
        }
    }

    @MainActor
    static func resolveTabBarController() -> UITabBarController? {
        if let root = UIKitBridge.keyWindow?.rootViewController?.hc_findTabBarController() {
            return root
        }
        return UIKitBridge.topViewController?.hc_findTabBarController()
            ?? UIKitBridge.topViewController?.tabBarController
    }
}

// MARK: - 根页：恢复 TabBar

private struct RootTabBarRestorer: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> RestorerController {
        RestorerController()
    }

    func updateUIViewController(_ uiViewController: RestorerController, context: Context) {}

    final class RestorerController: UIViewController {
        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            // 仅在导航栈回到根时恢复（count == 1 或尚未挂到导航）
            let count = navigationController?.viewControllers.count ?? 1
            if count <= 1 {
                TabBarVisibility.setHidden(false)
                navigationController?.interactivePopGestureRecognizer?.isEnabled = true
            }
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            let count = navigationController?.viewControllers.count ?? 1
            if count <= 1 {
                TabBarVisibility.setHidden(false)
            }
        }
    }
}

// MARK: - 二级页：隐藏 TabBar

private struct SecondaryPageUIKitBridge: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> BridgeController {
        BridgeController()
    }

    func updateUIViewController(_ uiViewController: BridgeController, context: Context) {}

    final class BridgeController: UIViewController {
        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            applyHidesBottomBarWhenPushed()
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            applyHidesBottomBarWhenPushed()
            navigationController?.interactivePopGestureRecognizer?.isEnabled = false
            TabBarVisibility.setHidden(true)
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            navigationController?.interactivePopGestureRecognizer?.isEnabled = false
            TabBarVisibility.setHidden(true)
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            restoreTabBarIfPoppingToRoot()
        }

        override func viewDidDisappear(_ animated: Bool) {
            super.viewDidDisappear(animated)
            // Bridge 嵌在 HostingController 里，`isMovingFromParent` 往往为 false；
            // disappear 后再根据导航栈判断一次，确保返回根页能显示 TabBar。
            restoreTabBarIfPoppingToRoot(forceCheckStack: true)
        }

        /// 判断「本二级页」是否正在被 pop，若回到根页则显示 TabBar
        private func restoreTabBarIfPoppingToRoot(forceCheckStack: Bool = false) {
            guard let page = pushedPageViewController() else {
                // 已脱离导航，直接恢复
                TabBarVisibility.setHidden(false)
                return
            }

            let nav = navigationController ?? page.navigationController
            let pageLeaving =
                page.isMovingFromParent
                || page.isBeingDismissed
                || transitionCoordinator?.viewController(forKey: .from).map { from in
                    from === page || page.isDescendant(of: from)
                } ?? false

            // pop 完成后栈里通常只剩根；或 page 已不在栈中
            let pageStillInStack = nav?.viewControllers.contains(where: { $0 === page }) ?? false
            let stackCount = nav?.viewControllers.count ?? 0
            let landedOnRoot = !pageStillInStack || stackCount <= 1

            if pageLeaving || (forceCheckStack && landedOnRoot) {
                if landedOnRoot || pageLeaving {
                    // 若是向更深一层 push，栈会变长且 page 仍在栈中 → 不恢复
                    if pageStillInStack && stackCount > 1 && !page.isMovingFromParent {
                        return
                    }
                    TabBarVisibility.setHidden(false)
                    nav?.interactivePopGestureRecognizer?.isEnabled = true
                }
            }
        }

        private func applyHidesBottomBarWhenPushed() {
            guard let page = pushedPageViewController() else { return }
            page.hidesBottomBarWhenPushed = true
        }

        private func pushedPageViewController() -> UIViewController? {
            var cursor: UIViewController? = self
            while let current = cursor {
                if let nav = current.navigationController,
                   nav.viewControllers.contains(where: { $0 === current }) {
                    return current
                }
                cursor = current.parent
            }
            return navigationController?.topViewController
        }
    }
}

private extension UIViewController {
    func isDescendant(of ancestor: UIViewController) -> Bool {
        var cursor: UIViewController? = self
        while let current = cursor {
            if current === ancestor { return true }
            cursor = current.parent
        }
        return false
    }

    func hc_findTabBarController() -> UITabBarController? {
        if let tab = self as? UITabBarController { return tab }
        if let tab = tabBarController { return tab }
        for child in children {
            if let found = child.hc_findTabBarController() { return found }
        }
        return presentedViewController?.hc_findTabBarController()
    }
}
