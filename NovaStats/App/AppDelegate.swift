import AppKit
import UserNotifications

final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        let prefs = Prefs.shared
        prefs.applyDock()
        Monitor.shared.start()
        GameMode.shared.updateWatching()
        Hotkeys.shared.register()
        UNUserNotificationCenter.current().delegate = self
        if prefs.anyAlert { Alerts.shared.requestPermission() }
        switch Updates.shared.start() {
        case .open: Windows.shared.showDashboard()
        case .quiet: break
        case .normal:
            if (prefs.openOnLaunch || !prefs.showMenuBar) && !Links.quiet { Windows.shared.showDashboard() }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        Windows.shared.showDashboard()
        return false
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        urls.forEach(Links.open)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    // show alerts even while the app is in front
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        DispatchQueue.main.async { Windows.shared.showDashboard() }
        completionHandler()
    }
}
