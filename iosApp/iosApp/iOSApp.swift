import SwiftUI
import ComposeApp

@main
struct iOSApp: App {
    @UIApplicationDelegateAdaptor(OrientationLockAppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // First line of the process: it says a launch started at all, before UIKit, Kotlin or a
        // framework can end it. The rest of the trail follows it in the same file.
        LaunchTrail.begin()
        // A UIKit or Foundation crash never reaches the Kotlin hook, so it has its own recorder.
        LaunchTrail.installExceptionHandler()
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
