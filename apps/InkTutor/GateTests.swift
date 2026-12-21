@main
enum GateTests {
    static func main() {
        testDefaultsAndInitialState()
        testStartBaselinesWithoutTriggeringAndResetsBudget()
        testFirstNonNilAfterNilIsFreshBaseline()
        testStabilizeTriggerOnceAndDecimalBoundaries()
        testEditsRestartDelay()
        testRevertToBaselineCancels()
        testEmptyTokenCancelsPendingAndNeverTriggers()
        testBusyDefersAndKeepsLatestPending()
        testCooldownAndManualBehavior()
        testNilResetsVisibilityAndPendingOnly()
        testStopCancelsAndRequiresExplicitStart()
        testBudgetExhaustionDisables()
        testNonpositiveLimitDisables()
        testEdgeTimingsAndNonFiniteInputs()
        testValueSemantics()
        print("All AutoGate tests passed.")
    }

    private static func testDefaultsAndInitialState() {
        var gate = AutoGate()
        precondition(!gate.enabled, "Gate must start disabled before start()")
        precondition(gate.remaining == 12, "Default limit must be 12")
        precondition(!gate.sample("doc-1", now: 0.0, busy: false))
        precondition(!gate.sample("doc-1", now: 10.0, busy: false))
        precondition(!gate.enabled)
        precondition(gate.remaining == 12)
    }

    private static func testStartBaselinesWithoutTriggeringAndResetsBudget() {
        var gate = AutoGate(limit: 3, delay: 2.0, cooldown: 5.0)
        gate.start(baseline: "rev-base", now: 10.0)
        precondition(gate.enabled)
        precondition(gate.remaining == 3)
        precondition(!gate.sample("rev-base", now: 10.0, busy: false))
        precondition(!gate.sample("rev-base", now: 15.0, busy: false))
        precondition(!gate.sample("rev-base", now: 30.0, busy: false))
        precondition(gate.remaining == 3)

        precondition(!gate.sample("rev-1", now: 31.0, busy: false))
        precondition(gate.sample("rev-1", now: 33.0, busy: false))
        precondition(gate.remaining == 2)

        precondition(!gate.sample("rev-2", now: 40.0, busy: false))
        gate.start(baseline: "", now: 41.0)
        precondition(gate.enabled)
        precondition(gate.remaining == 3, "start() must reset session budget")
        precondition(!gate.sample("", now: 45.0, busy: false))
        precondition(!gate.sample("rev-nonempty", now: 46.0, busy: false))
        precondition(gate.sample("rev-nonempty", now: 48.0, busy: false))
        precondition(gate.remaining == 2)
    }

    private static func testFirstNonNilAfterNilIsFreshBaseline() {
        var gate = AutoGate(limit: 4, delay: 3.6, cooldown: 15.0)
        gate.start(baseline: nil, now: 0.0)
        precondition(gate.enabled && gate.remaining == 4)

        precondition(!gate.sample("view-a", now: 1.0, busy: false))
        precondition(!gate.sample("view-a", now: 10.0, busy: false), "First non-nil after nil must not trigger")
        precondition(!gate.sample("view-b", now: 11.0, busy: false))
        precondition(!gate.sample("view-b", now: 14.5, busy: false))
        precondition(gate.sample("view-b", now: 14.6, busy: false))
        precondition(gate.remaining == 3)

        var emptyStart = AutoGate(limit: 2, delay: 1.0, cooldown: 5.0)
        emptyStart.start(baseline: nil, now: 0.0)
        precondition(!emptyStart.sample("", now: 1.0, busy: false))
        precondition(!emptyStart.sample("", now: 5.0, busy: false))
        precondition(!emptyStart.sample("typed-1", now: 6.0, busy: false))
        precondition(emptyStart.sample("typed-1", now: 7.0, busy: false))
        precondition(emptyStart.remaining == 1)
    }

    private static func testStabilizeTriggerOnceAndDecimalBoundaries() {
        var gate = AutoGate()
        gate.start(baseline: "tok-0", now: 0.0)

        precondition(!gate.sample("tok-1", now: 1.2, busy: false))
        precondition(!gate.sample("tok-1", now: 4.799, busy: false))
        precondition(gate.sample("tok-1", now: 4.8, busy: false))
        precondition(gate.remaining == 11)

        precondition(!gate.sample("tok-1", now: 4.8, busy: false), "Must trigger only once per edit")
        precondition(!gate.sample("tok-1", now: 25.0, busy: false))

        precondition(!gate.sample("tok-2", now: 100.0, busy: false))
        precondition(!gate.sample("tok-2", now: 103.599, busy: false))
        precondition(gate.sample("tok-2", now: 103.6, busy: false))
        precondition(gate.remaining == 10)
    }

    private static func testEditsRestartDelay() {
        var gate = AutoGate(limit: 5, delay: 3.6, cooldown: 15.0)
        gate.start(baseline: "edit-0", now: 0.0)

        precondition(!gate.sample("edit-1", now: 1.0, busy: false))
        precondition(!gate.sample("edit-2", now: 3.0, busy: false))
        precondition(!gate.sample("edit-2", now: 4.6, busy: false))
        precondition(!gate.sample("edit-2", now: 6.5, busy: false))
        precondition(!gate.sample("edit-3", now: 6.55, busy: false))
        precondition(!gate.sample("edit-3", now: 10.14, busy: false))
        precondition(gate.sample("edit-3", now: 10.15, busy: false))
        precondition(!gate.sample("edit-3", now: 30.0, busy: false))
        precondition(gate.remaining == 4)
    }

    private static func testRevertToBaselineCancels() {
        var gate = AutoGate(limit: 5, delay: 3.6, cooldown: 15.0)
        gate.start(baseline: "orig", now: 0.0)

        precondition(!gate.sample("changed", now: 1.0, busy: false))
        precondition(!gate.sample("orig", now: 4.0, busy: false))
        precondition(!gate.sample("orig", now: 10.0, busy: false))
        precondition(!gate.sample("changed", now: 10.0, busy: false))
        precondition(!gate.sample("changed", now: 13.5, busy: false))
        precondition(gate.sample("changed", now: 13.6, busy: false))
        precondition(gate.remaining == 4)
    }

    private static func testEmptyTokenCancelsPendingAndNeverTriggers() {
        var gate = AutoGate(limit: 5, delay: 2.0, cooldown: 10.0)
        gate.start(baseline: "base-tok", now: 0.0)

        precondition(!gate.sample("draft-tok", now: 1.0, busy: false))
        precondition(!gate.sample("", now: 2.0, busy: false))
        precondition(!gate.sample("", now: 10.0, busy: false))
        precondition(!gate.sample("base-tok", now: 15.0, busy: false))
        precondition(!gate.sample("draft-tok", now: 16.0, busy: false))
        precondition(!gate.sample("draft-tok", now: 17.9, busy: false))
        precondition(gate.sample("draft-tok", now: 18.0, busy: false))
        precondition(gate.remaining == 4)
    }

    private static func testBusyDefersAndKeepsLatestPending() {
        var gate = AutoGate(limit: 5, delay: 3.0, cooldown: 10.0)
        gate.start(baseline: "b0", now: 0.0)

        precondition(!gate.sample("b1", now: 1.0, busy: false))
        precondition(!gate.sample("b1", now: 4.0, busy: true))
        precondition(!gate.sample("b1", now: 6.0, busy: true))
        precondition(gate.sample("b1", now: 6.5, busy: false))
        precondition(gate.remaining == 4)

        precondition(!gate.sample("b2", now: 15.0, busy: true))
        precondition(!gate.sample("b3", now: 17.0, busy: true))
        precondition(!gate.sample("b3", now: 19.5, busy: false))
        precondition(gate.sample("b3", now: 20.0, busy: false))
        precondition(gate.remaining == 3)

        var fast = AutoGate(limit: 2, delay: 0.0, cooldown: 0.0)
        fast.start(baseline: "x0", now: 0.0)
        precondition(!fast.sample("x1", now: 1.0, busy: true))
        precondition(fast.sample("x1", now: 1.0, busy: false))
        precondition(fast.remaining == 1)
    }

    private static func testCooldownAndManualBehavior() {
        var gate = AutoGate(limit: 4, delay: 3.0, cooldown: 15.0)

        gate.manual("m0", now: 5.0)
        precondition(!gate.enabled, "manual() must never enable")
        precondition(gate.remaining == 4, "manual() must never consume budget")

        gate.start(baseline: "m0", now: 6.0)
        precondition(gate.enabled && gate.remaining == 4)
        precondition(!gate.sample("m1", now: 7.0, busy: false))
        precondition(!gate.sample("m1", now: 10.0, busy: false))
        precondition(!gate.sample("m1", now: 19.9, busy: false))
        precondition(gate.sample("m1", now: 20.0, busy: false))
        precondition(gate.remaining == 3)

        precondition(!gate.sample("m2", now: 21.0, busy: false))
        precondition(!gate.sample("m2", now: 34.9, busy: false))
        precondition(gate.sample("m2", now: 35.0, busy: false))
        precondition(gate.remaining == 2)

        precondition(!gate.sample("m3", now: 50.0, busy: false))
        gate.manual("m3", now: 51.0)
        precondition(gate.remaining == 2 && gate.enabled)
        precondition(!gate.sample("m3", now: 55.0, busy: false))
        precondition(!gate.sample("m4", now: 56.0, busy: false))
        precondition(!gate.sample("m4", now: 65.9, busy: false))
        precondition(gate.sample("m4", now: 66.0, busy: false))
        precondition(gate.remaining == 1)
    }

    private static func testNilResetsVisibilityAndPendingOnly() {
        var gate = AutoGate(limit: 2, delay: 2.0, cooldown: 10.0)
        gate.start(baseline: "n0", now: 0.0)

        precondition(!gate.sample("n1", now: 1.0, busy: false))
        precondition(gate.sample("n1", now: 3.0, busy: false))
        precondition(gate.remaining == 1 && gate.enabled)

        precondition(!gate.sample("n2", now: 4.0, busy: false))
        precondition(!gate.sample(nil, now: 5.0, busy: true))
        precondition(gate.enabled && gate.remaining == 1)

        precondition(!gate.sample("n2", now: 6.0, busy: false))
        precondition(!gate.sample("n2", now: 8.5, busy: false))
        precondition(!gate.sample("n3", now: 9.0, busy: false))
        precondition(!gate.sample("n3", now: 11.5, busy: false))
        precondition(!gate.sample("n3", now: 12.9, busy: false))
        precondition(gate.sample("n3", now: 13.0, busy: false))
        precondition(gate.remaining == 0 && !gate.enabled)
    }

    private static func testStopCancelsAndRequiresExplicitStart() {
        var gate = AutoGate(limit: 3, delay: 2.0, cooldown: 5.0)
        gate.start(baseline: "s0", now: 0.0)
        precondition(!gate.sample("s1", now: 1.0, busy: false))

        gate.stop()
        precondition(!gate.enabled)
        precondition(!gate.sample("s1", now: 5.0, busy: false))
        precondition(!gate.sample("s2", now: 10.0, busy: false))
        gate.manual("s2", now: 12.0)
        precondition(!gate.enabled)
        precondition(!gate.sample("s3", now: 20.0, busy: false))

        gate.start(baseline: "s2", now: 20.0)
        precondition(gate.enabled && gate.remaining == 3)
        precondition(!gate.sample("s3", now: 21.0, busy: false))
        precondition(gate.sample("s3", now: 23.0, busy: false))
        precondition(gate.remaining == 2)
    }

    private static func testBudgetExhaustionDisables() {
        var gate = AutoGate(limit: 2, delay: 1.0, cooldown: 2.0)
        gate.start(baseline: "e0", now: 0.0)

        precondition(!gate.sample("e1", now: 1.0, busy: false))
        precondition(gate.sample("e1", now: 2.0, busy: false))
        precondition(gate.remaining == 1 && gate.enabled)

        precondition(!gate.sample("e2", now: 3.0, busy: false))
        precondition(gate.sample("e2", now: 4.0, busy: false))
        precondition(gate.remaining == 0 && !gate.enabled)

        precondition(!gate.sample("e3", now: 10.0, busy: false))
        precondition(!gate.sample("e3", now: 20.0, busy: false))

        gate.start(baseline: "e3", now: 25.0)
        precondition(gate.enabled && gate.remaining == 2)
    }

    private static func testNonpositiveLimitDisables() {
        var zero = AutoGate(limit: 0, delay: 1.0, cooldown: 1.0)
        precondition(!zero.enabled && zero.remaining == 0)
        zero.start(baseline: "z0", now: 0.0)
        precondition(!zero.enabled && zero.remaining == 0)
        precondition(!zero.sample("z1", now: 1.0, busy: false))
        precondition(!zero.sample("z1", now: 5.0, busy: false))
        zero.manual("z1", now: 6.0)
        precondition(!zero.enabled && zero.remaining == 0)

        var negative = AutoGate(limit: -7, delay: 0.0, cooldown: 0.0)
        precondition(!negative.enabled && negative.remaining == 0)
        negative.start(baseline: "n0", now: 0.0)
        precondition(!negative.enabled && negative.remaining == 0)
        precondition(!negative.sample("n1", now: 1.0, busy: false))
    }

    private static func testEdgeTimingsAndNonFiniteInputs() {
        var instant = AutoGate(limit: 2, delay: 0.0, cooldown: 0.0)
        instant.start(baseline: "i0", now: 10.0)
        precondition(instant.sample("i1", now: 10.0, busy: false))
        precondition(!instant.sample("i1", now: 10.0, busy: false))
        precondition(instant.sample("i2", now: 10.0, busy: false))
        precondition(!instant.enabled && instant.remaining == 0)

        var safe = AutoGate(limit: 3, delay: -2.0, cooldown: -5.0)
        safe.start(baseline: "k0", now: 0.0)
        precondition(!safe.sample("k1", now: .nan, busy: false))
        precondition(!safe.sample("k1", now: .infinity, busy: false))
        safe.manual("k0", now: .nan)
        precondition(safe.sample("k1", now: 1.0, busy: false))
        precondition(safe.remaining == 2)

        var negTime = AutoGate(limit: 2, delay: 3.6, cooldown: 15.0)
        negTime.start(baseline: "t0", now: -100.0)
        precondition(!negTime.sample("t1", now: -50.0, busy: false))
        precondition(!negTime.sample("t1", now: -46.5, busy: false))
        precondition(negTime.sample("t1", now: -46.4, busy: false))

        var never = AutoGate(limit: 2, delay: .infinity, cooldown: 0.0)
        never.start(baseline: "u0", now: 0.0)
        precondition(!never.sample("u1", now: 1.0, busy: false))
        precondition(!never.sample("u1", now: 1_000_000.0, busy: false))
    }

    private static func testValueSemantics() {
        var original = AutoGate(limit: 3, delay: 2.0, cooldown: 10.0)
        original.start(baseline: "v0", now: 0.0)
        precondition(!original.sample("v1", now: 1.0, busy: false))

        var copy = original
        precondition(copy == original)
        precondition(copy.sample("v1", now: 3.0, busy: false))
        copy.stop()

        precondition(!copy.enabled && copy.remaining == 2)
        precondition(original.enabled && original.remaining == 3)
        precondition(copy != original)
        precondition(original.sample("v1", now: 3.0, busy: false))
    }
}
