import SwiftUI
import Network
import ComposeApp

@main
struct iOSApp: App {
    @UIApplicationDelegateAdaptor(OrientationLockAppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // iOS 26: the first Ktor/Darwin session built in a process can die inside
        // +[NSURLSessionConfiguration defaultSessionConfiguration] before any request is made
        // (KTOR-8670). Touching Network once, before Kotlin or Ktor is reached, is the documented way
        // around it: the framework is loaded and initialised by then.
        _ = nw_tls_create_options()
        // First line of the process: it says a launch started at all, before UIKit, Kotlin or a
        // framework can end it. The rest of the trail follows it in the same file.
        LaunchTrail.begin()
        // A UIKit or Foundation crash never reaches the Kotlin hook, so it has its own recorder.
        LaunchTrail.installExceptionHandler()
        LaunchTrail.append(
            "swift: tabs in Compose: \(NuvioComposeSurfaces.hostsTabsInsideCompose)"
        )
        BackgroundRefreshScheduler.register()
        LaunchTrail.append("swift: registered background refresh")
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.dark)
                .onOpenURL { url in
                    AppUrlBridgeKt.handleAppUrl(url: url.absoluteString)
                }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .background {
                BackgroundRefreshScheduler.schedule()
            }
        }
    }
}
