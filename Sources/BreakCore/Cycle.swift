import Foundation

/// Deadlines use system uptime. The UI converts to wall time only for display.
public struct Cycle {
    public enum Phase: Equatable {
        case idle, working(until: TimeInterval), warning(until: TimeInterval)
        case requestingLock, away, paused(until: TimeInterval), repair
    }

    public private(set) var phase: Phase = .idle
    public var interval: TimeInterval
    public var lead: TimeInterval

    public init(interval: TimeInterval, lead: TimeInterval) {
        self.interval = interval
        self.lead = lead
    }

    public var nextEvent: TimeInterval? {
        switch phase {
        case .working(let end): return end - lead
        case .warning(let end), .paused(let end): return end
        default: return nil
        }
    }

    public mutating func start(at now: TimeInterval) { phase = .working(until: now + interval) }
    public mutating func pause(until end: TimeInterval) { phase = .paused(until: end) }
    public mutating func repair() { phase = .repair }

    public mutating func tick(at now: TimeInterval) {
        guard let due = nextEvent, now >= due else { return }
        switch phase {
        // Even when the timer fires late, grant the entire warning period.
        case .working: phase = .warning(until: now + lead)
        case .warning: phase = .requestingLock
        case .paused: start(at: now)
        default: break
        }
    }

    // A postponed lock must still allow another full warning, even for long custom leads.
    public var snoozeDuration: TimeInterval { max(300, lead) }

    public mutating func snooze() {
        guard case .warning(let end) = phase else { return }
        phase = .working(until: end + snoozeDuration)
    }

    public mutating func restNow() {
        guard case .warning = phase else { return }
        phase = .requestingLock
    }

    public mutating func leave() {
        switch phase {
        case .working, .warning, .requestingLock: phase = .away
        default: break
        }
    }

    public mutating func returnToDesk(at now: TimeInterval) {
        if phase == .away { start(at: now) }
    }
}
