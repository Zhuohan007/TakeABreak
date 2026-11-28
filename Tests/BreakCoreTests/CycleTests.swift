import Testing
@testable import BreakCore

struct CycleTests {

    @Test func testWarningIsInsideInterval() {
        var cycle = Cycle(interval: 3000, lead: 60)
        cycle.start(at: 100)
        #expect(cycle.nextEvent == 3040)
        cycle.tick(at: 3039)
        #expect(cycle.phase == .working(until: 3100))
        cycle.tick(at: 3040)
        #expect(cycle.phase == .warning(until: 3100))
        cycle.tick(at: 3100)
        #expect(cycle.phase == .requestingLock)
        #expect(cycle.nextEvent == nil)
    }

    @Test func testLateWarningAlwaysGetsFullLead() {
        var cycle = Cycle(interval: 3000, lead: 60)
        cycle.start(at: 0)
        cycle.tick(at: 5000)
        #expect(cycle.phase == .warning(until: 5060))
        cycle.tick(at: 5059)
        #expect(cycle.phase == .warning(until: 5060))
    }

    @Test func testSnoozeExtendsOriginalDeadlineOnce() {
        var cycle = Cycle(interval: 3000, lead: 60)
        cycle.start(at: 0)
        cycle.tick(at: 2940)
        cycle.snooze()
        cycle.snooze()
        cycle.tick(at: 3000)
        #expect(cycle.phase == .working(until: 3300))
        cycle.tick(at: 3240)
        #expect(cycle.phase == .warning(until: 3300))
    }

    @Test func longWarningFitsInsidePostponedCycle() {
        var cycle = Cycle(interval: 3600, lead: 900)
        cycle.start(at: 0)
        cycle.tick(at: 2700)
        cycle.snooze()
        #expect(cycle.nextEvent == 3600)
        cycle.tick(at: 3600)
        #expect(cycle.phase == .warning(until: 4500))
    }

    @Test func testSleepOrLockCancelsAndReturnResets() {
        var cycle = Cycle(interval: 3000, lead: 60)
        cycle.start(at: 0)
        cycle.tick(at: 2940)
        cycle.leave()
        cycle.tick(at: 4000)
        #expect(cycle.phase == .away)
        cycle.returnToDesk(at: 5000)
        cycle.returnToDesk(at: 5010)
        #expect(cycle.phase == .working(until: 8000))
    }

    @Test func testPauseInvalidatesCountdown() {
        var cycle = Cycle(interval: 3000, lead: 60)
        cycle.start(at: 0)
        cycle.tick(at: 2940)
        cycle.pause(until: 6540)
        cycle.tick(at: 3000)
        cycle.leave()
        cycle.returnToDesk(at: 4500)
        #expect(cycle.phase == .paused(until: 6540))
        cycle.tick(at: 6540)
        #expect(cycle.phase == .working(until: 9540))
    }

    @Test func testManualRestOnlyInWarningAndCannotRepeat() {
        var cycle = Cycle(interval: 3000, lead: 60)
        cycle.start(at: 0)
        cycle.restNow()
        #expect(cycle.phase == .working(until: 3000))
        cycle.tick(at: 2940)
        cycle.restNow()
        cycle.snooze()
        #expect(cycle.phase == .requestingLock)
        cycle.leave()
        cycle.restNow()
        #expect(cycle.phase == .away)
    }

    @Test func testRepairRequiresExplicitRestart() {
        var cycle = Cycle(interval: 3000, lead: 60)
        cycle.repair()
        cycle.leave()
        cycle.returnToDesk(at: 10)
        cycle.tick(at: 6000)
        #expect(cycle.phase == .repair)
        #expect(cycle.nextEvent == nil)
    }

    @Test func testChangedSettingsScheduleFromNow() {
        var cycle = Cycle(interval: 3000, lead: 60)
        cycle.start(at: 0)
        cycle.tick(at: 2940)
        cycle.interval = 1500
        cycle.lead = 30
        cycle.start(at: 2970)
        cycle.tick(at: 3000)
        #expect(cycle.nextEvent == 4440)
    }
}
