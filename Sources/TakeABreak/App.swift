import AppKit
import BreakCore
import Combine

/// Keep the status item native. SwiftUI is loaded for settings and reminders on demand.
@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let model = Model()
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()
    private let status = NSMenuItem()
    private let focus = NSMenuItem()
    private var observation: AnyCancellable?

    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem.button?.image = StretchArtwork.menu
        statusItem.button?.setAccessibilityLabel("TakeABreak 休息提醒")
        statusItem.button?.toolTip = "TakeABreak · 休息提醒"

        menu.autoenablesItems = false
        menu.delegate = self
        status.isEnabled = false
        menu.addItem(status)
        menu.addItem(.separator())
        add(focus, title: "前往锁屏提醒", action: #selector(focusReminder))
        add(NSMenuItem(), title: "设置…", action: #selector(settings), key: ",")
        menu.addItem(.separator())
        add(NSMenuItem(), title: "退出 TakeABreak", action: #selector(quit), key: "q")
        statusItem.menu = menu
        model.launch()
    }

    private func add(_ item: NSMenuItem, title: String, action: Selector, key: String = "") {
        item.title = title
        item.action = action
        item.target = self
        item.keyEquivalent = key
        menu.addItem(item)
    }

    func menuWillOpen(_ menu: NSMenu) {
        refreshMenu()
        observation = model.$cycle.dropFirst().sink { [weak self] _ in
            // @Published notifies before the new state has been assigned.
            DispatchQueue.main.async { self?.refreshMenu() }
        }
    }

    func menuDidClose(_ menu: NSMenu) { observation = nil }

    private func refreshMenu() {
        status.title = model.status
        if case .warning = model.cycle.phase { focus.isHidden = false }
        else { focus.isHidden = true }
    }

    @objc private func focusReminder() { model.focusReminder() }
    @objc private func settings() { model.settings() }
    @objc private func quit() { NSApp.terminate(nil) }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        model.settings()
        return true
    }
}
