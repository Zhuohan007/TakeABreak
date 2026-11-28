import Foundation
import Testing
@testable import BreakCore

struct TimingSettingsTests {
    @Test func fractionalMinutesAndLegacyValues() {
        let domain = "TakeABreak.tests." + UUID().uuidString
        let prefs = UserDefaults(suiteName: domain)!
        defer { prefs.removePersistentDomain(forName: domain) }
        #expect(TimingSettings(defaults: prefs) == TimingSettings())
        prefs.set(60, forKey: "minutes")
        prefs.set(10, forKey: "lead")
        let old = TimingSettings(defaults: prefs)
        #expect(old == TimingSettings(interval: 3600, lead: 10))
        #expect(TimingSettings.parseMinutes(TimingSettings.minutesText(seconds: old.lead)) == 10)
        let edited = TimingSettings(interval: 210 * 60, lead: 450, pause: 45)
        edited.save(to: prefs)
        #expect(TimingSettings(defaults: prefs) == edited)
    }

    @Test func decimalInputAndInvalidValues() {
        #expect(TimingSettings.parseMinutes(" ０.５ ") == 30)
        #expect(TimingSettings.parseMinutes("37.25") == 2235)
        for text in ["", ".", "-1", "0", "NaN", "1e99", "5分钟", "3.2.1"] {
            #expect(TimingSettings.parseMinutes(text) == nil)
        }
    }
}
