import AppKit
import BreakCore
import ServiceManagement
import SwiftUI

@MainActor
final class Model: NSObject, ObservableObject, NSWindowDelegate {
    @Published private(set) var cycle: Cycle
    @Published private(set) var enabled: Bool
    @Published var checking = false
    @Published var message = ""
    @Published var loginMessage = ""
    @Published var loginEnabled = SMAppService.mainApp.status == .enabled
    private let prefs = UserDefaults.standard
    private var timer: Timer?
    private var generation = 0
    private var unavailable: Set<String> = []
    private var settingsWindow: NSWindow?
    private var panel: ReminderPanel?
    private var previewOpen = false
    private var closedWarningDeadline: TimeInterval?
    private var now: Double { ProcessInfo.processInfo.systemUptime }
    @Published private(set) var timing: TimingSettings

    override init() {
        let settings = TimingSettings(defaults: UserDefaults.standard)
        timing = settings
        cycle = Cycle(interval: Double(settings.interval), lead: Double(settings.lead))
        enabled = prefs.bool(forKey: "enabled")
        super.init()
    }

    func launch() {
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification,
                     NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification,
                     NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification] {
            workspace.addObserver(self, selector: #selector(workspaceChanged), name: name, object: nil)
        }
        for name in ["com.apple.screenIsLocked", "com.apple.screenIsUnlocked"] {
            DistributedNotificationCenter.default().addObserver(self, selector: #selector(lockChanged),
                                                               name: .init(name), object: nil)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(screenChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        if enabled {
            let remaining = prefs.double(forKey: "pauseUntil") - Date().timeIntervalSince1970
            if remaining > 0 { cycle.pause(until: now + remaining) }
            else { cycle.start(at: now) }
            reconcile()
        } else { settings() }
    }

    private var desktopAvailable: Bool {
        guard unavailable.isEmpty, let session = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
        return session[kCGSessionOnConsoleKey as String] as? Bool == true && session["CGSSessionScreenIsLocked"] as? Bool != true
    }

    @objc private func workspaceChanged(_ note: Notification) {
        let pairs = [(NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification, "sleep"),
                     (NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification, "session"),
                     (NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification, "display")]
        for (leave, back, reason) in pairs {
            if note.name == leave { availability(reason, away: true) }
            if note.name == back { availability(reason, away: false) }
        }
    }

    @objc private func lockChanged(_ note: Notification) {
        availability("locked", away: note.name.rawValue == "com.apple.screenIsLocked")
    }

    private func availability(_ reason: String, away: Bool) {
        let previous = cycle.phase
        if away { unavailable.insert(reason); cycle.leave() }
        else {
            unavailable.remove(reason)
            if desktopAvailable {
                if case .paused = cycle.phase {
                    let remaining = prefs.double(forKey: "pauseUntil") - Date().timeIntervalSince1970
                    if remaining > 0 { cycle.pause(until: now + remaining) }
                    else { cycle.start(at: now) }
                } else { cycle.returnToDesk(at: now) }
            }
        }
        if previous != cycle.phase { reconcile() }
        else if away && previewOpen { hidePanel() }
    }

    @objc private func screenChanged() {
        if case .warning = cycle.phase {
            cycle.start(at: now)
            reconcile()
        } else if previewOpen { hidePanel() }
    }

    func save(settings: TimingSettings, login: Bool) {
        if login != loginEnabled {
            do {
                if login { try SMAppService.mainApp.register() }
                else { try SMAppService.mainApp.unregister() }
            } catch {
                loginMessage = "登录项保存失败。请检查系统设置中的「登录项」，再点保存。"
                return
            }
            refreshLogin()
        }

        guard settings != timing else { return }
        let restart = settings.interval != timing.interval || settings.lead != timing.lead
        timing = settings
        settings.save(to: prefs)
        guard restart else { return }
        cycle.interval = Double(settings.interval)
        cycle.lead = Double(settings.lead)
        switch cycle.phase {
        case .working, .warning: cycle.start(at: now)
        default: return
        }
        reconcile()
    }

    var isPaused: Bool {
        if case .paused = cycle.phase { return true }
        return false
    }

    var canPause: Bool {
        switch cycle.phase {
        case .working, .warning: return true
        default: return false
        }
    }

    func pause() {
        guard canPause else { return }
        let duration = Double(timing.pause)
        prefs.set(Date().addingTimeInterval(duration).timeIntervalSince1970, forKey: "pauseUntil")
        cycle.pause(until: now + duration)
        reconcile()
    }

    func resume() {
        prefs.removeObject(forKey: "pauseUntil")
        cycle.start(at: now)
        reconcile()
    }

    func checkAndStart() {
        guard !checking else { return }
        checking = true
        message = ""
        Task {
            let installed = await LockShortcut.installed()
            checking = false
            guard installed else {
                message = "请先添加“TakeABreak Lock”快捷指令，保留原名称，再试一次。"
                return
            }
            enabled = true
            prefs.set(true, forKey: "enabled")
            resume()
            settingsWindow?.close()
        }
    }

    func installShortcut() {
        guard let url = Bundle.main.url(forResource: LockShortcut.name, withExtension: "shortcut"),
              NSWorkspace.shared.open(url) else {
            message = "请在「快捷指令」中新建“TakeABreak Lock”，加入「锁定屏幕」动作。"
            return
        }
    }

    private func refreshLogin() {
        let status = SMAppService.mainApp.status
        loginEnabled = status == .enabled || status == .requiresApproval
        loginMessage = status == .requiresApproval ? "请在系统设置的「登录项」中允许 TakeABreak。" : ""
    }

    private func reconcile() {
        generation += 1
        let token = generation
        timer?.invalidate()
        timer = nil
        if !desktopAvailable { cycle.leave() }
        if case .warning(let deadline) = cycle.phase {
            if closedWarningDeadline != deadline { showReminder(deadline: deadline, preview: false) }
        } else {
            closedWarningDeadline = nil
            hidePanel()
        }

        if cycle.phase == .requestingLock {
            Task {
                guard token == generation, desktopAvailable else { return }
                let success = await LockShortcut.run()
                guard token == generation else { return }
                if !success { failLock(); return }
                // The command may finish before the system announces the lock.
                try? await Task.sleep(for: .seconds(3))
                guard token == generation else { return }
                if !desktopAvailable { cycle.leave(); reconcile() }
                else { failLock() }
            }
        } else if let deadline = cycle.nextEvent {
            let t = Timer(timeInterval: max(0.001, deadline - now), repeats: false) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, token == self.generation else { return }
                    if case .warning(let end) = self.cycle.phase, self.panel?.isVisible != true,
                       self.closedWarningDeadline != end {
                        self.cycle.start(at: self.now)
                    } else { self.cycle.tick(at: self.now) }
                    self.reconcile()
                }
            }
            RunLoop.main.add(t, forMode: .common)
            timer = t
        }
    }

    private func failLock() {
        enabled = false
        prefs.set(false, forKey: "enabled")
        cycle.repair()
        message = "未能确认 Mac 已锁屏。请检查锁屏快捷指令，再重新开始计时。"
        reconcile()
        settings()
    }

    func settings() {
        refreshLogin()
        if settingsWindow == nil {
            let window = SettingsWindow(contentViewController: NSHostingController(rootView: SettingsView(model: self)))
            window.delegate = self
            window.title = "TakeABreak"
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        if window === settingsWindow { settingsWindow = nil }
        if window === panel {
            if !previewOpen, case .warning(let deadline) = cycle.phase {
                closedWarningDeadline = deadline
            }
            hidePanel()
        }
    }

    func focusReminder() {
        if panel == nil, case .warning(let deadline) = cycle.phase {
            showReminder(deadline: deadline, preview: false)
        }
        panel?.makeKeyAndOrderFront(nil)
    }

    func preview() {
        if case .warning = cycle.phase { return }
        showReminder(deadline: now + cycle.lead, preview: true)
    }

    private func hidePanel() {
        panel?.dismiss()
        panel = nil
        previewOpen = false
    }

    private func showReminder(deadline: Double, preview: Bool) {
        hidePanel()
        previewOpen = preview
        let reminder = ReminderPanel(deadline: deadline, preview: preview, snoozeSeconds: Int(cycle.snoozeDuration)) { [weak self] action in
            guard let self else { return }
            if preview { self.hidePanel(); return }
            guard case .warning = self.cycle.phase else { return }
            switch action {
            case .dismiss: return // Only the preview view sends this action.
            case .snooze: self.cycle.snooze()
            case .rest: self.cycle.restNow()
            }
            self.reconcile()
        }
        reminder.delegate = self
        panel = reminder
        reminder.present()
    }

    var status: String {
        func clock(_ end: Double) -> String {
            Date().addingTimeInterval(end - now).formatted(date: .omitted, time: .shortened)
        }
        switch cycle.phase {
        case .working(let end): return "下次休息 " + clock(end)
        case .warning(let end): return "即将锁屏 " + clock(end)
        case .paused(let end): return "暂停至 " + clock(end)
        case .requestingLock: return "正在锁屏…"
        case .away: return "回来后开始下一轮"
        case .repair: return "锁屏需要重新设置"
        case .idle: return "尚未开始计时"
        }
    }
}
