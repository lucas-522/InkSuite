public struct AutoGate: Equatable {
    private let limit: Int
    private let delay: Double
    private let cooldown: Double

    public private(set) var enabled: Bool
    public private(set) var remaining: Int

    private var baseline: String?
    private var pendingToken: String?
    private var pendingSince: Double?
    private var lastTriggerAt: Double?

    public init(limit: Int = 12, delay: Double = 3.6, cooldown: Double = 15) {
        let clampedLimit = max(0, limit)
        self.limit = clampedLimit
        self.delay = delay.isNaN ? 0 : max(0, delay)
        self.cooldown = cooldown.isNaN ? 0 : max(0, cooldown)
        self.enabled = false
        self.remaining = clampedLimit
        self.baseline = nil
        self.pendingToken = nil
        self.pendingSince = nil
        self.lastTriggerAt = nil
    }

    public mutating func start(baseline: String?, now: Double) {
        _ = now
        self.remaining = self.limit
        self.enabled = self.limit > 0
        self.baseline = baseline
        self.pendingToken = nil
        self.pendingSince = nil
    }

    public mutating func stop() {
        self.enabled = false
        self.baseline = nil
        self.pendingToken = nil
        self.pendingSince = nil
    }

    public mutating func sample(_ token: String?, now: Double, busy: Bool) -> Bool {
        guard self.enabled, self.remaining > 0, now.isFinite else {
            return false
        }

        guard let current = token else {
            self.baseline = nil
            self.pendingToken = nil
            self.pendingSince = nil
            return false
        }

        guard let activeBaseline = self.baseline else {
            self.baseline = current
            self.pendingToken = nil
            self.pendingSince = nil
            return false
        }

        if current.isEmpty || current == activeBaseline {
            self.pendingToken = nil
            self.pendingSince = nil
            return false
        }

        if self.pendingToken != current {
            self.pendingToken = current
            self.pendingSince = now
        }

        guard let since = self.pendingSince,
              AutoGate.hasElapsed(self.delay, since: since, now: now)
        else {
            return false
        }

        guard !busy else {
            return false
        }

        if let lastTrigger = self.lastTriggerAt,
           !AutoGate.hasElapsed(self.cooldown, since: lastTrigger, now: now)
        {
            return false
        }

        self.baseline = current
        self.pendingToken = nil
        self.pendingSince = nil
        self.lastTriggerAt = now
        self.remaining -= 1
        if self.remaining <= 0 {
            self.remaining = 0
            self.enabled = false
        }
        return true
    }

    public mutating func manual(_ token: String, now: Double) {
        self.baseline = token
        self.pendingToken = nil
        self.pendingSince = nil
        if now.isFinite {
            self.lastTriggerAt = now
        }
    }

    private static func hasElapsed(_ duration: Double, since start: Double, now: Double) -> Bool {
        guard now.isFinite, start.isFinite else {
            return false
        }
        if duration <= 0 {
            return now >= start
        }
        if !duration.isFinite {
            return false
        }
        let elapsed = now - start
        if elapsed >= duration {
            return true
        }
        let scale = max(1.0, max(abs(now), abs(start)))
        let tolerance = min(duration * 0.5, 4.0 * Double.ulpOfOne * scale)
        return elapsed + tolerance >= duration
    }
}
