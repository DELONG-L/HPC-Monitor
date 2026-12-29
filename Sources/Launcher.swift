import AppKit
import ServiceManagement
@main struct Launcher {
    @MainActor static func main() {
        if CommandLine.arguments.contains("--login-status") {
            let status = SMAppService.mainApp.status
            print(Bundle.main.bundlePath, status == .enabled ? "enabled" : "status=\(status.rawValue)")
            return
        }
        let app = NSApplication.shared
        let delegate = MonitorApp()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}
