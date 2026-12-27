import AppKit
import Observation
import Sparkle

// finds new versions and installs them. sparkle downloads, checks the signature
// and swaps the app, this decides when and shows it in the app's own look
@Observable
final class Updates: NSObject, SPUUpdaterDelegate, SPUUserDriver {
    static let shared = Updates()
    static let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    static let page = URL(string: "https://github.com/Mammad-Ali/nova-stats/releases/latest")!

    enum Step: Equatable {
        case none, checking, latest, noAnswer, wrongPlace, found, loading(Double), installing, failed(String)
    }

    private(set) var step = Step.none
    private(set) var version = "" // the new one
    private(set) var ready = false // downloaded, only a restart is missing
    private(set) var fresh = false // just updated, worth saying once

    @ObservationIgnored private var updater: SPUUpdater?
    @ObservationIgnored private var asked = false // someone pressed "check now"
    @ObservationIgnored private var wanted = false // someone pressed "update"
    @ObservationIgnored private var restart: (() -> Void)?
    @ObservationIgnored private var size = 0.0
    @ObservationIgnored private var got = 0.0
    @ObservationIgnored private var away = 0

    enum Launch { case normal, open, quiet }

    // says how the app should start: after an update it comes back the way it was
    func start() -> Launch {
        let defaults = UserDefaults.standard
        let last = defaults.string(forKey: "lastVersion")
        fresh = last != nil && last != Self.current
        defaults.set(Self.current, forKey: "lastVersion")

        let updater = SPUUpdater(hostBundle: .main, applicationBundle: .main, userDriver: self, delegate: self)
        if (try? updater.start()) != nil {
            self.updater = updater
            // found before the app was closed, and the next look may be hours away
            if daily, let found = defaults.string(forKey: "foundVersion"),
               found != defaults.string(forKey: "skippedVersion"),
               found.compare(Self.current, options: .numeric) == .orderedDescending {
                version = found
                step = .found
            }
        }

        let before = defaults.string(forKey: "beforeUpdate")
        defaults.removeObject(forKey: "beforeUpdate")
        guard fresh, let before else { return .normal }
        if before == "open" { return .open }
        // starting up put us in front, give that back
        NSRunningApplication.runningApplications(withBundleIdentifier: before).first?.activate()
        return .quiet
    }

    // once a day
    var daily: Bool {
        get {
            access(keyPath: \.daily)
            return updater?.automaticallyChecksForUpdates ?? false
        }
        set { withMutation(keyPath: \.daily) { updater?.automaticallyChecksForUpdates = newValue } }
    }

    // download and install without asking
    var alone: Bool {
        get {
            access(keyPath: \.alone)
            return updater?.automaticallyDownloadsUpdates ?? false
        }
        set {
            withMutation(keyPath: \.alone) { updater?.automaticallyDownloadsUpdates = newValue }
            if newValue, step == .found, !ready { updater?.checkForUpdatesInBackground() }
        }
    }

    var installing: Bool {
        switch step {
        case .loading, .installing: true
        default: false
        }
    }

    func check() {
        guard updater?.canCheckForUpdates == true else { return }
        asked = true
        updater?.checkForUpdates()
    }

    func install() {
        if let restart {
            step = .installing
            restart()
        } else {
            wanted = true
            step = .loading(0)
            updater?.checkForUpdates()
        }
    }

    // not this version, the next one shows up again
    func close() {
        if step == .found { UserDefaults.standard.set(version, forKey: "skippedVersion") }
        step = .none
        fresh = false
    }

    // every second. an update that came by itself waits until nobody looks
    func tick(screenOff: Bool) {
        guard ready, alone, screenOff, !GameMode.shared.active, !TestLab.shared.running else {
            away = 0
            return
        }
        away += 1
        if away == 20 { install() }
    }

    // MARK: sparkle asks

    func updater(_ updater: SPUUpdater, shouldDownloadReleaseNotesForUpdate item: SUAppcastItem) -> Bool { false }

    func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
                 immediateInstallationBlock block: @escaping () -> Void) -> Bool {
        found(item)
        restart = block
        ready = true
        // pressed "update" while it was downloading by itself
        if wanted { DispatchQueue.main.async { self.install() } }
        return true
    }

    // whatever went wrong, don't stay on "getting version…"
    func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: (any Error)?) {
        guard installing || step == .checking, restart == nil else { return }
        if let error {
            step = installing ? .failed(error.localizedDescription) : .noAnswer
        } else {
            step = .none
        }
        wanted = false
        asked = false
    }

    private func found(_ item: SUAppcastItem) {
        version = item.displayVersionString
        step = .found
        UserDefaults.standard.set(version, forKey: "foundVersion")
    }

    func updaterWillRelaunchApplication(_ updater: SPUUpdater) {
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "com.apple.finder"
        UserDefaults.standard.set(Windows.shared.dashboardOpen ? "open" : front, forKey: "beforeUpdate")
    }

    func show(_ request: SPUUpdatePermissionRequest, reply: @escaping (SUUpdatePermissionResponse) -> Void) {
        reply(SUUpdatePermissionResponse(automaticUpdateChecks: true, sendSystemProfile: false))
    }

    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {
        if !wanted { step = .checking }
    }

    func showUpdateFound(with item: SUAppcastItem, state: SPUUserUpdateState, reply: @escaping (SPUUserUpdateChoice) -> Void) {
        if wanted {
            version = item.displayVersionString
            return reply(.install)
        }
        reply(.dismiss)
        let skipped = UserDefaults.standard.string(forKey: "skippedVersion") == item.displayVersionString
        if asked || !skipped { found(item) }
        if !asked, !skipped { tell() }
        asked = false
    }

    func showUpdateNotFoundWithError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        step = asked || wanted ? .latest : .none
        asked = false
        wanted = false
        UserDefaults.standard.removeObject(forKey: "foundVersion")
        acknowledgement()
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(6))
            if step == .latest { step = .none }
        }
    }

    func showUpdaterError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        // opened right from the disk image or from downloads, where macOS lets nobody replace it
        let places: [SUError?] = [.runningFromDiskImageError, .runningTranslocated]
        if places.contains(SUError(rawValue: OSStatus((error as NSError).code))) {
            step = asked || wanted ? .wrongPlace : .none
        } else {
            step = wanted ? .failed(error.localizedDescription) : asked ? .noAnswer : .none
        }
        asked = false
        wanted = false
        acknowledgement()
    }

    func showDownloadInitiated(cancellation: @escaping () -> Void) {
        got = 0
        step = .loading(0)
    }

    func showDownloadDidReceiveExpectedContentLength(_ length: UInt64) {
        size = Double(length)
    }

    func showDownloadDidReceiveData(ofLength length: UInt64) {
        got += Double(length)
        if size > 0 { step = .loading(min(got / size, 1)) }
    }

    func showDownloadDidStartExtractingUpdate() { step = .installing }
    func showExtractionReceivedProgress(_ progress: Double) {}
    func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) { reply(.install) }

    func showInstallingUpdate(withApplicationTerminated terminated: Bool, retryTerminatingApplication: @escaping () -> Void) {
        step = .installing
    }

    func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) { acknowledgement() }
    func showUpdateReleaseNotes(with data: SPUDownloadData) {}
    func showUpdateReleaseNotesFailedToDownloadWithError(_ error: any Error) {}

    func dismissUpdateInstallation() {
        wanted = false
        switch step {
        case .checking, .loading, .installing: step = .none
        default: break
        }
    }

    // once per version, for people who only see the menu bar. shows up only if
    // notifications are allowed already
    private func tell() {
        let defaults = UserDefaults.standard
        guard defaults.string(forKey: "toldVersion") != version else { return }
        defaults.set(version, forKey: "toldVersion")
        if !Windows.shared.dashboardOnScreen {
            Alerts.shared.post("Nova Stats \(version) is out", "Open the dashboard to update.")
        }
    }
}
