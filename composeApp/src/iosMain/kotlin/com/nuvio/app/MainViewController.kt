package com.nuvio.app

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.uikit.OnFocusBehavior
import androidx.compose.ui.window.ComposeUIViewController
import com.nuvio.app.core.diagnostics.installCrashHandler
import com.nuvio.app.core.diagnostics.recordLaunchStage
import com.nuvio.app.core.log.installUnifiedLogWriter
import com.nuvio.app.core.ui.LocalFold
import com.nuvio.app.core.ui.LocalVerticalBarPadding
import com.nuvio.app.core.ui.NativeProfileSwitcherController
import com.nuvio.app.navigation.AppRoute
import platform.UIKit.UIColor
import platform.UIKit.UIViewController

private val nuvioBackgroundColor = UIColor(red = 0.051, green = 0.051, blue = 0.051, alpha = 1.0)

@Suppress("unused")
fun MainViewController(): UIViewController = nuvioComposeViewController {
    App()
}

@Suppress("unused")
fun MainViewController(
    initialTabName: String,
    useNativeTabBar: Boolean,
    useTabletFloatingTabBar: Boolean,
    onNavigate: (AppRoute, Boolean) -> Unit,
    onGoBack: () -> Unit,
    onReplace: (AppRoute) -> Unit,
    onActivate: (String) -> Unit,
    onTabTitles: (String, String, String, String, String, String) -> Unit,
    appGateController: AppGateController,
    verticalBar: VerticalBar,
): UIViewController {
    installUnifiedLogWriter()
    val initialTab = AppScreenTab.fromName(initialTabName)
    return nuvioComposeViewController(verticalBar) {
        App(
            initialTab = initialTab,
            useNativeNavigation = true,
            useNativeTabBar = useNativeTabBar,
            useTabletFloatingTabBar = useTabletFloatingTabBar,
            ownsAppRuntime = initialTab == AppScreenTab.Home,
            bypassAppGate = true,
            onNavigate = onNavigate,
            onGoBack = onGoBack,
            onReplace = onReplace,
            onActivate = { tab -> onActivate(tab.name) },
            onTabTitles = onTabTitles,
            appGateController = appGateController,
        )
    }
}

@Suppress("unused")
fun ScreenViewController(
    route: AppRoute,
    onNavigate: (AppRoute, Boolean) -> Unit,
    onGoBack: () -> Unit,
    onReplace: (AppRoute) -> Unit,
    onActivate: (String) -> Unit,
    appGateController: AppGateController,
    verticalBar: VerticalBar,
    hinge: Hinge,
): UIViewController = nuvioComposeViewController(verticalBar, hinge) {
    App(
        initialRoute = route,
        useNativeNavigation = true,
        ownsAppRuntime = false,
        bypassAppGate = true,
        onNavigate = onNavigate,
        onGoBack = onGoBack,
        onReplace = onReplace,
        onActivate = { tab -> onActivate(tab.name) },
        appGateController = appGateController,
    )
}

@Suppress("unused")
@OptIn(ExperimentalComposeUiApi::class)
fun AppGateViewController(
    appGateController: AppGateController,
    nativeProfileSwitcherController: NativeProfileSwitcherController,
    onActivate: (String) -> Unit,
    onAppReady: (Boolean) -> Unit,
    onMainContentMountChanged: (Boolean) -> Unit,
    onMainContentVisibleChanged: (Boolean) -> Unit,
    verticalBar: VerticalBar,
): UIViewController {
    // The gate is the first surface a launch builds, and it was the one path with no crash handler
    // installed: an exception thrown there ended the process without leaving a single line behind.
    installCrashHandler()
    recordLaunchStage("gate-controller")
    return ComposeUIViewController(
        configure = {
            onFocusBehavior = OnFocusBehavior.DoNothing
            opaque = false
            // iOS 26 draws two Compose surfaces at once while a transition is on screen, and the
            // parallel path parks the main thread inside nextDrawable for up to a second per push
            // (CMP-11097). The gate is one long sequence of pushes — the access code, the profile, the
            // home screen — so this is the surface that must never wait on the layer.
            parallelRendering = false
        },
        content = {
            CompositionLocalProvider(LocalVerticalBarPadding provides verticalBar.padding) {
                AppGateOverlay(
                    onActivate = { tab -> onActivate(tab.name) },
                    onAppReady = onAppReady,
                    onMainContentMountChanged = onMainContentMountChanged,
                    onMainContentVisibleChanged = onMainContentVisibleChanged,
                    nativeProfileSwitcherController = nativeProfileSwitcherController,
                    appGateController = appGateController,
                )
            }
        },
    ).apply {
        view.backgroundColor = UIColor.clearColor
    }
}

@OptIn(ExperimentalComposeUiApi::class)
private fun nuvioComposeViewController(
    verticalBar: VerticalBar = VerticalBar(),
    hinge: Hinge = Hinge(),
    content: @androidx.compose.runtime.Composable () -> Unit,
): UIViewController {
    installCrashHandler()
    recordLaunchStage("compose-start")
    return ComposeUIViewController(
        configure = {
            onFocusBehavior = OnFocusBehavior.DoNothing
            // See AppGateViewController: one surface at a time, so a push cannot park the main thread
            // on the layer the previous screen still owns.
            parallelRendering = false
        },
        content = {
            CompositionLocalProvider(
                LocalVerticalBarPadding provides verticalBar.padding,
                LocalFold provides hinge.fold,
                content = content,
            )
        },
    ).apply {
        view.backgroundColor = nuvioBackgroundColor
    }
}
