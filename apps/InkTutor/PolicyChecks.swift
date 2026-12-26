import Foundation

@main
struct PolicyChecks {
    static func main() {
        testModeSpecsAndInitialState()
        testModeCooldownsAndWindowBoundaries()
        testBalancedFeedbackTransitions()
        testManualBehavior()
        testReopenAndHistoryNormalization()
        testModeSwitching()
        testClockRollbackAndFutureRecords()
        testAbnormalInputs()
    }

    private static func approxEqual(_ lhs: Double, _ rhs: Double, tolerance: Double = 1e-9) -> Bool {
        lhs.isFinite && rhs.isFinite && abs(lhs - rhs) <= tolerance
    }

    private static func testModeSpecsAndInitialState() {
        precondition(FeedbackPolicy.Mode.allCases == [.economy, .balanced, .practice])
        precondition(FeedbackPolicy.Mode.economy.rawValue == "economy")
        precondition(FeedbackPolicy.Mode.balanced.rawValue == "balanced")
        precondition(FeedbackPolicy.Mode.practice.rawValue == "practice")

        var economy = FeedbackPolicy(mode: .economy)
        precondition(economy.mode == .economy)
        precondition(economy.history.isEmpty)
        precondition(economy.delay == 10.0)
        precondition(economy.limit == 8)
        precondition(economy.remaining(at: 1000.0) == 8)
        precondition(economy.wait(at: 1000.0) == 0.0)
        precondition(economy.recordAuto(at: 1000.0))
        precondition(economy.history == [1000.0])
        precondition(economy.remaining(at: 1000.0) == 7)
        precondition(economy.wait(at: 1000.0) == 480.0)

        var balanced = FeedbackPolicy(mode: .balanced)
        precondition(balanced.delay == 8.0)
        precondition(balanced.limit == 15)
        precondition(balanced.remaining(at: 1000.0) == 15)
        precondition(balanced.wait(at: 1000.0) == 0.0)
        precondition(balanced.recordAuto(at: 1000.0))
        precondition(balanced.remaining(at: 1000.0) == 14)
        precondition(balanced.wait(at: 1000.0) == 180.0)

        var practice = FeedbackPolicy(mode: .practice)
        precondition(practice.delay == 5.0)
        precondition(practice.limit == 30)
        precondition(practice.remaining(at: 1000.0) == 30)
        precondition(practice.wait(at: 1000.0) == 0.0)
        precondition(practice.recordAuto(at: 1000.0))
        precondition(practice.remaining(at: 1000.0) == 29)
        precondition(practice.wait(at: 1000.0) == 60.0)

        let a = FeedbackPolicy(mode: .balanced, history: [200.0, .nan, 100.0])
        let b = FeedbackPolicy(mode: .balanced, history: [100.0, 200.0])
        precondition(a == b)
        precondition(FeedbackPolicy(mode: .economy) != FeedbackPolicy(mode: .balanced))
    }

    private static func testModeCooldownsAndWindowBoundaries() {
        var economy = FeedbackPolicy(mode: .economy)
        for index in 0..<8 {
            let t = 10_000.0 + Double(index) * 480.0
            if index > 0 {
                precondition(approxEqual(economy.wait(at: t - 0.5), 0.5))
                precondition(!economy.recordAuto(at: t - 0.5))
            }
            precondition(economy.wait(at: t) == 0.0)
            precondition(economy.recordAuto(at: t))
        }
        precondition(economy.remaining(at: 13_360.0) == 0)
        precondition(approxEqual(economy.wait(at: 13_599.5), 240.5))
        precondition(!economy.recordAuto(at: 13_600.0))
        precondition(economy.remaining(at: 13_600.0) == 1)
        precondition(economy.wait(at: 13_840.0) == 0.0)
        precondition(economy.recordAuto(at: 13_840.0))

        let clustered = (0..<8).map { 1000.0 + Double($0) * 60.0 }
        var econClustered = FeedbackPolicy(mode: .economy, history: clustered)
        precondition(econClustered.remaining(at: 2000.0) == 0)
        precondition(econClustered.wait(at: 2000.0) == 2600.0)
        precondition(econClustered.remaining(at: 4599.5) == 0)
        precondition(approxEqual(econClustered.wait(at: 4599.5), 0.5))
        precondition(!econClustered.recordAuto(at: 4599.5))
        precondition(econClustered.remaining(at: 4600.0) == 1)
        precondition(econClustered.wait(at: 4600.0) == 0.0)
        precondition(econClustered.recordAuto(at: 4600.0))

        var practice = FeedbackPolicy(mode: .practice)
        for index in 0..<30 {
            let t = 10_000.0 + Double(index) * 60.0
            precondition(practice.recordAuto(at: t))
        }
        precondition(practice.history.count == 30)
        precondition(practice.remaining(at: 11_800.0) == 0)
        precondition(practice.wait(at: 11_800.0) == 1800.0)
        precondition(!practice.recordAuto(at: 13_599.5))
        precondition(approxEqual(practice.wait(at: 13_599.5), 0.5))
        precondition(practice.remaining(at: 13_600.0) == 1)
        precondition(practice.wait(at: 13_600.0) == 0.0)
        precondition(practice.recordAuto(at: 13_600.0))
        precondition(practice.history.count == 30)
        precondition(practice.history.first == 10_060.0)
        precondition(practice.history.last == 13_600.0)
        precondition(practice.remaining(at: 13_600.0) == 0)

        var balanced = FeedbackPolicy(mode: .balanced)
        for index in 0..<15 {
            let t = 10_000.0 + Double(index) * 180.0
            precondition(balanced.recordAuto(at: t))
        }
        precondition(balanced.remaining(at: 13_599.0) == 0)
        precondition(balanced.wait(at: 13_599.0) == 1.0)
        precondition(!balanced.recordAuto(at: 13_599.0))
        precondition(balanced.remaining(at: 13_600.0) == 1)
        precondition(balanced.wait(at: 13_600.0) == 0.0)
        precondition(balanced.recordAuto(at: 13_600.0))
    }

    private static func testBalancedFeedbackTransitions() {
        var policy = FeedbackPolicy(mode: .balanced)
        precondition(policy.recordAuto(at: 1000.0))
        precondition(policy.wait(at: 1000.0) == 180.0)

        policy.finish(.quiet)
        precondition(policy.wait(at: 1000.0) == 180.0)
        precondition(!policy.recordAuto(at: 1179.0))
        precondition(policy.recordAuto(at: 1180.0))

        policy.finish(.quiet)
        precondition(policy.wait(at: 1180.0) == 360.0)
        precondition(!policy.recordAuto(at: 1539.0))
        precondition(policy.recordAuto(at: 1540.0))

        policy.finish(.quiet)
        precondition(policy.wait(at: 1540.0) == 600.0)
        let atThreeQuiets = policy
        policy.finish(.quiet)
        precondition(policy.wait(at: 1540.0) == 600.0)
        precondition(policy == atThreeQuiets)
        precondition(!policy.recordAuto(at: 2139.0))
        precondition(policy.recordAuto(at: 2140.0))

        policy.finish(.correction)
        precondition(policy.wait(at: 2140.0) == 45.0)
        precondition(!policy.recordAuto(at: 2184.0))
        precondition(policy.recordAuto(at: 2185.0))

        policy.finish(.quiet)
        precondition(policy.wait(at: 2185.0) == 180.0)
        policy.finish(.quiet)
        precondition(policy.wait(at: 2185.0) == 360.0)

        policy.finish(.other)
        precondition(policy.wait(at: 2185.0) == 180.0)
        policy.finish(.quiet)
        precondition(policy.wait(at: 2185.0) == 180.0)
        policy.finish(.quiet)
        precondition(policy.wait(at: 2185.0) == 360.0)

        var economy = FeedbackPolicy(mode: .economy)
        precondition(economy.recordAuto(at: 1000.0))
        let economyBefore = economy
        economy.finish(.correction)
        economy.finish(.quiet)
        economy.finish(.quiet)
        economy.finish(.quiet)
        economy.finish(.other)
        precondition(economy == economyBefore)
        precondition(economy.wait(at: 1000.0) == 480.0)

        var practice = FeedbackPolicy(mode: .practice)
        precondition(practice.recordAuto(at: 1000.0))
        let practiceBefore = practice
        practice.finish(.correction)
        practice.finish(.quiet)
        practice.finish(.quiet)
        precondition(practice == practiceBefore)
        precondition(practice.wait(at: 1000.0) == 60.0)
    }

    private static func testManualBehavior() {
        var economy = FeedbackPolicy(mode: .economy)
        economy.manual(at: 1000.0)
        precondition(economy.history.isEmpty)
        precondition(economy.remaining(at: 1000.0) == 8)
        precondition(economy.wait(at: 1000.0) == 45.0)
        precondition(approxEqual(economy.wait(at: 1044.5), 0.5))
        precondition(!economy.recordAuto(at: 1044.5))
        precondition(economy.wait(at: 1045.0) == 0.0)
        precondition(economy.recordAuto(at: 1045.0))

        var practice = FeedbackPolicy(mode: .practice)
        practice.manual(at: 1000.0)
        precondition(practice.history.isEmpty)
        precondition(practice.remaining(at: 1000.0) == 30)
        precondition(practice.wait(at: 1000.0) == 45.0)
        precondition(practice.wait(at: 1045.0) == 0.0)

        var balanced = FeedbackPolicy(mode: .balanced)
        balanced.manual(at: 1000.0)
        precondition(balanced.history.isEmpty)
        precondition(balanced.remaining(at: 1000.0) == 15)
        precondition(balanced.wait(at: 1000.0) == 60.0)
        precondition(balanced.wait(at: 1059.0) == 1.0)
        precondition(balanced.wait(at: 1060.0) == 0.0)

        var noShorten = FeedbackPolicy(mode: .economy)
        precondition(noShorten.recordAuto(at: 1000.0))
        noShorten.manual(at: 1100.0)
        precondition(noShorten.wait(at: 1145.0) == 335.0)
        precondition(!noShorten.recordAuto(at: 1145.0))
        precondition(noShorten.wait(at: 1480.0) == 0.0)

        var extendBalanced = FeedbackPolicy(mode: .balanced)
        precondition(extendBalanced.recordAuto(at: 1000.0))
        extendBalanced.finish(.correction)
        extendBalanced.manual(at: 1000.0)
        precondition(extendBalanced.wait(at: 1045.0) == 15.0)
        precondition(!extendBalanced.recordAuto(at: 1045.0))
        precondition(extendBalanced.wait(at: 1060.0) == 0.0)
        precondition(extendBalanced.recordAuto(at: 1060.0))

        let exhaustedHistory = (0..<8).map { 1000.0 + Double($0) * 60.0 }
        var exhausted = FeedbackPolicy(mode: .economy, history: exhaustedHistory)
        precondition(exhausted.remaining(at: 4580.0) == 0)
        exhausted.manual(at: 4580.0)
        precondition(exhausted.history == exhaustedHistory)
        precondition(exhausted.remaining(at: 4600.0) == 1)
        precondition(exhausted.wait(at: 4600.0) == 25.0)
        precondition(!exhausted.recordAuto(at: 4600.0))
        precondition(exhausted.wait(at: 4625.0) == 0.0)
        precondition(exhausted.recordAuto(at: 4625.0))

        var repeated = FeedbackPolicy(mode: .balanced)
        repeated.manual(at: 1000.0)
        repeated.manual(at: 1020.0)
        repeated.manual(at: 900.0)
        precondition(repeated.wait(at: 1020.0) == 60.0)
        precondition(repeated.wait(at: 1079.0) == 1.0)
        precondition(repeated.wait(at: 1080.0) == 0.0)
    }

    private static func testReopenAndHistoryNormalization() {
        let messy = FeedbackPolicy(
            mode: .balanced,
            history: [300.0, .nan, 100.0, .infinity, 200.0, -.infinity, .signalingNaN]
        )
        precondition(messy.history == [100.0, 200.0, 300.0])

        let oversizedInput = Array(stride(from: 3500.0, through: 100.0, by: -100.0))
        let capped = FeedbackPolicy(mode: .practice, history: oversizedInput)
        precondition(capped.history.count == 30)
        precondition(capped.history.first == 600.0)
        precondition(capped.history.last == 3500.0)

        var session1 = FeedbackPolicy(mode: .balanced)
        precondition(session1.recordAuto(at: 1000.0))
        session1.finish(.quiet)
        precondition(session1.recordAuto(at: 1180.0))
        session1.finish(.quiet)
        precondition(session1.wait(at: 1180.0) == 360.0)

        let session2 = FeedbackPolicy(mode: .balanced, history: session1.history)
        precondition(session2.history == [1000.0, 1180.0])
        precondition(session2.remaining(at: 1200.0) == 13)
        precondition(session2.wait(at: 1200.0) == 160.0)

        let duplicates = FeedbackPolicy(mode: .economy, history: Array(repeating: 1000.0, count: 8))
        precondition(duplicates.remaining(at: 4599.0) == 0)
        precondition(duplicates.wait(at: 4599.0) == 1.0)
        precondition(duplicates.remaining(at: 4600.0) == 8)
        precondition(duplicates.wait(at: 4600.0) == 0.0)
    }

    private static func testModeSwitching() {
        var economy = FeedbackPolicy(mode: .economy)
        precondition(economy.recordAuto(at: 1000.0))
        precondition(economy.wait(at: 1060.0) == 420.0)

        var practice = FeedbackPolicy(mode: .practice, history: economy.history)
        precondition(practice.remaining(at: 1060.0) == 29)
        precondition(practice.wait(at: 1060.0) == 0.0)
        precondition(practice.recordAuto(at: 1060.0))
        for index in 2..<10 {
            precondition(practice.recordAuto(at: 1000.0 + Double(index) * 60.0))
        }
        precondition(practice.history.count == 10)

        var downgraded = FeedbackPolicy(mode: .economy, history: practice.history)
        precondition(downgraded.remaining(at: 2100.0) == 0)
        precondition(downgraded.wait(at: 2100.0) == 2620.0)
        precondition(downgraded.remaining(at: 4600.0) == 0)
        precondition(downgraded.wait(at: 4600.0) == 120.0)
        precondition(!downgraded.recordAuto(at: 4600.0))
        precondition(downgraded.remaining(at: 4660.0) == 0)
        precondition(downgraded.wait(at: 4660.0) == 60.0)
        precondition(!downgraded.recordAuto(at: 4660.0))
        precondition(downgraded.remaining(at: 4719.0) == 0)
        precondition(downgraded.wait(at: 4719.0) == 1.0)
        precondition(!downgraded.recordAuto(at: 4719.0))
        precondition(downgraded.remaining(at: 4720.0) == 1)
        precondition(downgraded.wait(at: 4720.0) == 0.0)
        precondition(downgraded.recordAuto(at: 4720.0))
    }

    private static func testClockRollbackAndFutureRecords() {
        var futureOne = FeedbackPolicy(mode: .economy, history: [5000.0])
        precondition(futureOne.remaining(at: 4000.0) == 7)
        precondition(futureOne.wait(at: 4000.0) == 1480.0)
        precondition(!futureOne.recordAuto(at: 4000.0))
        precondition(!futureOne.recordAuto(at: 5479.0))
        precondition(futureOne.wait(at: 5479.0) == 1.0)
        precondition(futureOne.wait(at: 5480.0) == 0.0)
        precondition(futureOne.recordAuto(at: 5480.0))

        var rollback = FeedbackPolicy(mode: .balanced)
        precondition(rollback.recordAuto(at: 2000.0))
        precondition(rollback.remaining(at: 1500.0) == 14)
        precondition(rollback.wait(at: 1500.0) == 680.0)
        precondition(!rollback.recordAuto(at: 1500.0))

        var futureFull = FeedbackPolicy(mode: .economy, history: Array(repeating: 5000.0, count: 8))
        precondition(futureFull.remaining(at: 1000.0) == 0)
        precondition(futureFull.wait(at: 1000.0) == 7600.0)
        precondition(!futureFull.recordAuto(at: 1000.0))
        precondition(futureFull.remaining(at: 8599.0) == 0)
        precondition(futureFull.wait(at: 8599.0) == 1.0)
        precondition(futureFull.remaining(at: 8600.0) == 8)
        precondition(futureFull.wait(at: 8600.0) == 0.0)

        var futureManual = FeedbackPolicy(mode: .balanced)
        futureManual.manual(at: 5000.0)
        precondition(futureManual.wait(at: 4000.0) == 1060.0)
        precondition(!futureManual.recordAuto(at: 4000.0))
        precondition(futureManual.wait(at: 5060.0) == 0.0)
        precondition(futureManual.recordAuto(at: 5060.0))
    }

    private static func testAbnormalInputs() {
        var policy = FeedbackPolicy(mode: .balanced)
        let invalidTimes: [Double] = [.nan, .signalingNaN, .infinity, -.infinity]
        for bad in invalidTimes {
            let snapshot = policy
            precondition(policy.remaining(at: bad) == 0)
            precondition(policy.wait(at: bad) == .infinity)
            precondition(!policy.recordAuto(at: bad))
            policy.manual(at: bad)
            precondition(policy == snapshot)
        }

        let zeroPolicy = FeedbackPolicy(mode: .practice, history: [-0.0])
        precondition(zeroPolicy.history == [0.0])
        precondition(zeroPolicy.wait(at: 0.0) == 60.0)
        let zeroWait = zeroPolicy.wait(at: 60.0)
        precondition(zeroWait == 0.0 && zeroWait.sign == .plus)

        var negativeEpoch = FeedbackPolicy(mode: .practice, history: [-100.0])
        precondition(negativeEpoch.remaining(at: 0.0) == 29)
        precondition(negativeEpoch.wait(at: -50.0) == 10.0)
        precondition(negativeEpoch.wait(at: -40.0) == 0.0)
        precondition(negativeEpoch.recordAuto(at: -40.0))

        var realistic = FeedbackPolicy(mode: .balanced)
        let epoch = 1_700_000_000.0
        precondition(realistic.recordAuto(at: epoch))
        precondition(realistic.wait(at: epoch + 100.0) == 80.0)
        precondition(realistic.remaining(at: epoch + 3599.0) == 14)
        precondition(realistic.remaining(at: epoch + 3600.0) == 15)
    }
}
