import Foundation

struct FeedbackPolicy: Equatable {
    enum Mode: String, CaseIterable {
        case economy
        case balanced
        case practice
    }

    enum Result {
        case quiet
        case correction
        case other
    }

    private static let windowSeconds: Double = 3600.0
    private static let maxHistoryCount: Int = 30
    private static let balancedDefaultInterval: Double = 180.0
    private static let balancedCorrectionInterval: Double = 45.0
    private static let balancedQuietIntervals: [Double] = [180.0, 360.0, 600.0]

    let mode: Mode
    private(set) var history: [Double]
    private var balancedInterval: Double
    private var quietStreak: Int
    private var lastManualAt: Double?

    init(mode: Mode, history: [Double] = []) {
        self.mode = mode
        let normalized = history
            .filter { $0.isFinite }
            .map { $0 == 0.0 ? 0.0 : $0 }
            .sorted()
        if normalized.count > Self.maxHistoryCount {
            self.history = Array(normalized.suffix(Self.maxHistoryCount))
        } else {
            self.history = normalized
        }
        self.balancedInterval = Self.balancedDefaultInterval
        self.quietStreak = 0
        self.lastManualAt = nil
    }

    var delay: Double {
        switch mode {
        case .economy:
            return 10.0
        case .balanced:
            return 8.0
        case .practice:
            return 5.0
        }
    }

    var limit: Int {
        switch mode {
        case .economy:
            return 8
        case .balanced:
            return 15
        case .practice:
            return 30
        }
    }

    private var autoInterval: Double {
        switch mode {
        case .economy:
            return 480.0
        case .balanced:
            return balancedInterval
        case .practice:
            return 60.0
        }
    }

    private var manualCooldown: Double {
        switch mode {
        case .economy, .practice:
            return 45.0
        case .balanced:
            return 60.0
        }
    }

    private func activeRecords(at now: Double) -> [Double] {
        history.filter { (now - $0) < Self.windowSeconds }
    }

    func remaining(at now: Double) -> Int {
        guard now.isFinite else {
            return 0
        }
        let activeCount = activeRecords(at: now).count
        return max(0, limit - activeCount)
    }

    func wait(at now: Double) -> Double {
        guard now.isFinite else {
            return .infinity
        }

        var requiredWait: Double = 0.0

        if let lastAuto = history.last {
            let autoWait = autoInterval - (now - lastAuto)
            if autoWait > requiredWait {
                requiredWait = autoWait
            }
        }

        if let lastManual = lastManualAt {
            let manualWait = manualCooldown - (now - lastManual)
            if manualWait > requiredWait {
                requiredWait = manualWait
            }
        }

        let active = activeRecords(at: now)
        if active.count >= limit {
            let releaseIndex = active.count - limit
            let budgetWait = Self.windowSeconds - (now - active[releaseIndex])
            if budgetWait > requiredWait {
                requiredWait = budgetWait
            }
        }

        return requiredWait > 0.0 ? requiredWait : 0.0
    }

    mutating func recordAuto(at now: Double) -> Bool {
        guard now.isFinite else {
            return false
        }
        guard remaining(at: now) > 0, wait(at: now) == 0.0 else {
            return false
        }
        let timestamp = now == 0.0 ? 0.0 : now
        history.append(timestamp)
        if history.count > Self.maxHistoryCount {
            history.removeFirst(history.count - Self.maxHistoryCount)
        }
        return true
    }

    mutating func finish(_ result: Result) {
        guard mode == .balanced else {
            return
        }
        switch result {
        case .quiet:
            quietStreak = min(quietStreak + 1, Self.balancedQuietIntervals.count)
            balancedInterval = Self.balancedQuietIntervals[quietStreak - 1]
        case .correction:
            quietStreak = 0
            balancedInterval = Self.balancedCorrectionInterval
        case .other:
            quietStreak = 0
            balancedInterval = Self.balancedDefaultInterval
        }
    }

    mutating func manual(at now: Double) {
        guard now.isFinite else {
            return
        }
        let timestamp = now == 0.0 ? 0.0 : now
        if let existing = lastManualAt {
            lastManualAt = max(existing, timestamp)
        } else {
            lastManualAt = timestamp
        }
    }
}
