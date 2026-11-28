import AppKit
import BreakCore
import SwiftUI

/// Let the native field editor finish before the clicked control receives its mouse event.
final class SettingsWindow: NSWindow {
    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown,
           let editor = firstResponder as? NSTextView, editor.isFieldEditor {
            let field = (editor.delegate as? NSView) ?? editor
            if !field.bounds.contains(field.convert(event.locationInWindow, from: nil)) {
                makeFirstResponder(nil)
            }
        }
        super.sendEvent(event)
    }
}

private final class SettingsDraft: ObservableObject {
    @Published var interval: String
    @Published var lead: String
    @Published var pause: String

    @Published var loginEnabled: Bool

    init(_ settings: TimingSettings, loginEnabled: Bool) {
        self.loginEnabled = loginEnabled
        interval = TimingSettings.minutesText(seconds: settings.interval)
        lead = TimingSettings.minutesText(seconds: settings.lead)
        pause = TimingSettings.minutesText(seconds: settings.pause)
    }

    var values: TimingSettings? {
        guard let work = TimingSettings.parseMinutes(interval),
              let warning = TimingSettings.parseMinutes(lead),
              let duration = TimingSettings.parseMinutes(pause), warning < work else { return nil }
        return TimingSettings(interval: work, lead: warning, pause: duration)
    }

    var validationMessage: String? {
        for (title, input) in [("休息间隔", interval), ("提前提醒", lead), ("暂停时长", pause)] {
            if TimingSettings.parseMinutes(input) == nil { return "请为“" + title + "”输入有效的正数分钟，可用小数。" }
        }
        return values == nil ? "提前提醒须短于休息间隔。" : nil
    }

}

struct SettingsView: View {
    @ObservedObject var model: Model
    @StateObject private var fields: SettingsDraft

    init(model: Model) {
        self.model = model
        _fields = StateObject(wrappedValue: SettingsDraft(model.timing, loginEnabled: model.loginEnabled))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text("休息提醒").font(.system(size: 26, weight: .semibold))
                Text(model.enabled ? model.status : "设定工作时长，给起身活动留一点时间。")
                    .foregroundStyle(.secondary)
            }
            .padding(.bottom, 20)

            Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 16) {
                minuteRow("休息间隔", icon: "clock", text: $fields.interval)
                Divider().gridCellColumns(2)
                minuteRow("提前提醒", icon: "bell", text: $fields.lead)
                Divider().gridCellColumns(2)
                minuteRow("暂停时长", icon: "pause.circle", text: $fields.pause)
                Divider().gridCellColumns(2)
                GridRow {
                    Label("登录时启动", systemImage: "power")
                    Toggle("登录时启动", isOn: $fields.loginEnabled)
                        .toggleStyle(.switch).labelsHidden().frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .labelStyle(.titleAndIcon)
            .padding(16)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))

            if let message = fields.validationMessage { notice(message) }
            if !model.loginMessage.isEmpty { notice(model.loginMessage) }
            if !model.enabled {
                VStack(alignment: .leading, spacing: 8) {
                    Text("连接系统锁屏").font(.headline)
                    Text("添加随附的快捷指令，让 Mac 在提醒结束时锁屏。")
                        .foregroundStyle(.secondary)
                    Button("添加锁屏快捷指令…", action: model.installShortcut)
                }.padding(.top, 20)
            }
            if !model.message.isEmpty { notice(model.message) }
            Divider().padding(.vertical, 18)
            HStack {
                Button("预览提醒", action: model.preview)
                Spacer()
                if !model.enabled {
                    Button(model.checking ? "正在检查…" : "开始计时", action: model.checkAndStart)
                        .disabled(model.checking)
                } else {
                    if model.isPaused {
                        Button("恢复计时", action: model.resume)
                    } else {
                        Button("暂停提醒", action: model.pause).disabled(!model.canPause)
                    }
                }
                Button("保存") {
                    guard let values = fields.values else { return }
                    model.save(settings: values, login: fields.loginEnabled)
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut("s", modifiers: .command)
                .disabled(fields.values == nil ||
                          (fields.values == model.timing && fields.loginEnabled == model.loginEnabled))
            }
        }
        .padding(24).frame(width: 396)
    }

    private func minuteRow(_ title: String, icon: String, text: Binding<String>) -> some View {
        GridRow {
            Label(title, systemImage: icon)
            HStack(spacing: 8) {
                Spacer()
                TextField(title, text: text)
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .frame(width: 78)
                    .accessibilityLabel(title + "，分钟")
                Text("分钟").foregroundStyle(.secondary)
            }
        }
    }

    private func notice(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.circle")
            .font(.callout).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
    }
}

enum ReminderAction {
    case dismiss, snooze, rest
}

struct ReminderView: View {
    @Environment(\.colorScheme) private var colorScheme
    let deadline: Double
    let preview: Bool
    var snoozeSeconds: Int = 300
    let action: (ReminderAction) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                Image(nsImage: StretchArtwork.reminder)
                    .renderingMode(.template)
                    .foregroundStyle(colorScheme == .dark ? Color(red: 1, green: 0.75, blue: 0.52)
                                                         : Color(red: 0.57, green: 0.28, blue: 0.18))
                    .frame(width: 34).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        let seconds = max(0, Int(ceil(deadline - ProcessInfo.processInfo.systemUptime)))
                        Text("\(seconds) 秒后锁屏")
                            .monospacedDigit().font(.system(size: 20, weight: .semibold))
                    }
                    Text(preview ? "提醒预览，本次不会锁屏。" : "收个尾，起来走两步吧。")
                        .foregroundStyle(.secondary)
                }
            }
            HStack {
                Spacer()
                if preview {
                    Button("结束预览") { action(.dismiss) }
                } else {
                    Button("稍后 \(TimingSettings.minutesText(seconds: snoozeSeconds)) 分钟") { action(.snooze) }
                    Button("现在休息") { action(.rest) }.buttonStyle(.borderedProminent)
                }
            }.padding(.top, 18)
        }.padding(18).frame(width: 320)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 15))
    }
}

private final class ReminderHost: NSHostingView<ReminderView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class ReminderPanel: NSPanel {
    private var previewTimer: Timer?
    override var canBecomeKey: Bool { true }
    init(deadline: Double, preview: Bool, snoozeSeconds: Int, action: @escaping (ReminderAction) -> Void) {
        let view = ReminderHost(rootView: ReminderView(deadline: deadline, preview: preview, snoozeSeconds: snoozeSeconds, action: action))
        super.init(contentRect: NSRect(origin: .zero, size: view.fittingSize),
                   styleMask: [.titled, .closable, .nonactivatingPanel], backing: .buffered, defer: false)
        contentView = view
        title = preview ? "休息提醒预览" : "休息提醒"
        setAccessibilityLabel(title)
        isReleasedWhenClosed = false
        standardWindowButton(.miniaturizeButton)?.isHidden = true
        standardWindowButton(.zoomButton)?.isHidden = true
        standardWindowButton(.closeButton)?.toolTip = preview ? "关闭预览" : "关闭窗口，仍按原定时间锁屏"
        hasShadow = true
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        if preview {
            previewTimer = Timer.scheduledTimer(withTimeInterval: max(1, deadline - ProcessInfo.processInfo.systemUptime),
                                                repeats: false) { _ in action(.dismiss) }
        }
    }
    deinit { previewTimer?.invalidate() }

    func dismiss() {
        previewTimer?.invalidate()
        orderOut(nil)
    }

    func present() {
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        guard let bounds = screen?.visibleFrame else { return }
        setFrameTopLeftPoint(NSPoint(x: bounds.maxX - frame.width - 18, y: bounds.maxY - 12))
        orderFrontRegardless()
        NSAccessibility.post(element: self, notification: .announcementRequested,
            userInfo: [.announcement: (contentView as? NSHostingView<ReminderView>).map {
                $0.rootView.preview ? "休息提醒预览" : "将在 \(Int(ceil($0.rootView.deadline - ProcessInfo.processInfo.systemUptime))) 秒后锁屏"
            } ?? "休息提醒", .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
}
