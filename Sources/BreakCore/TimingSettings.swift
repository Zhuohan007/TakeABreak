import Foundation

/// Settings are edited in minutes and scheduled to the nearest second.
public struct TimingSettings: Equatable {
    public let interval: Int
    public let lead: Int
    public let pause: Int

    public init(interval: Int = 3000, lead: Int = 60, pause: Int = 3600) {
        self.interval = interval
        self.lead = lead
        self.pause = pause
    }

    public init(defaults: UserDefaults) {
        // Earlier versions stored the interval in minutes and the warning in seconds.
        let work = Self.seconds(minutes: defaults.double(forKey: "minutes")) ?? 3000
        let warning = Self.seconds(minutes: defaults.double(forKey: "lead") / 60) ?? 60
        if warning < work {
            interval = work
            lead = warning
        } else {
            interval = 3000
            lead = 60
        }
        pause = Self.seconds(minutes: defaults.double(forKey: "pauseMinutes")) ?? 3600
    }

    public func save(to defaults: UserDefaults) {
        defaults.set(Double(interval) / 60, forKey: "minutes")
        defaults.set(lead, forKey: "lead")
        defaults.set(Double(pause) / 60, forKey: "pauseMinutes")
    }

    public static func parseMinutes(_ text: String) -> Int? {
        let input = text.precomposedStringWithCompatibilityMapping
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: Locale.current.decimalSeparator ?? ".", with: ".")
        guard !input.isEmpty, input.allSatisfy({ "0123456789.".contains($0) }),
              let minutes = Double(input) else { return nil }
        return seconds(minutes: minutes)
    }

    private static func seconds(minutes: Double) -> Int? {
        let value = (minutes * 60).rounded()
        guard value.isFinite, value >= 1, value <= Double(Int32.max) else { return nil }
        return Int(value)
    }

    public static func minutesText(seconds: Int) -> String {
        (Double(seconds) / 60).formatted(.number.grouping(.never).precision(.fractionLength(0...4)))
    }
}
