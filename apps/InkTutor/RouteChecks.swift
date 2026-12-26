@main
internal struct RouteChecks {
    internal static func main() {
        testInitialUnavailableState()
        testIdleSelectionAndIdempotence()
        testBoundTransitionsAndGenerationRoll()
        testInvalidBoundFallbackToUnavailable()
        testEmptyAndDuplicateKeyInitialization()
        testValueSemanticsAndTypeConformances()
    }

    private static func testInitialUnavailableState() {
        var guardState = RouteGuard(keys: ["north", "south"])

        precondition(guardState.binding == .unavailable, "initial binding must be unavailable")
        precondition(guardState.target == nil, "initial target must be nil")
        precondition(guardState.epoch == 0, "initial epoch must be 0")

        precondition(!guardState.permits(.standard, at: 0, observing: .unavailable), "unavailable must never permit standard")
        precondition(!guardState.permits(.workspace("north"), at: 0, observing: .unavailable), "unavailable must never permit workspace")
        precondition(!guardState.permits(.standard, at: 0, observing: .idle), "mismatched live binding must not permit")

        precondition(!guardState.choose(.standard), "choose standard must fail while unavailable")
        precondition(!guardState.choose(.workspace("north")), "choose workspace must fail while unavailable")
        precondition(!guardState.choose(nil), "choose nil must fail while unavailable")
        precondition(guardState.binding == .unavailable && guardState.target == nil && guardState.epoch == 0)

        precondition(!guardState.sync(.unavailable), "sync unavailable from unavailable must report no change")
        precondition(!guardState.sync(.bound("west", "gen-1")), "unknown bound key from unavailable must normalize with no change")
        precondition(!guardState.sync(.bound("north", "")), "empty generation from unavailable must normalize with no change")
        precondition(!guardState.sync(.bound("west", "")), "unknown key and empty generation must normalize with no change")
        precondition(guardState.epoch == 0, "unchanged sync must not increment epoch")
    }

    private static func testIdleSelectionAndIdempotence() {
        var guardState = RouteGuard(keys: ["north", "south"])

        precondition(guardState.sync(.idle), "sync to idle must report change")
        precondition(guardState.binding == .idle)
        precondition(guardState.target == nil)
        precondition(guardState.epoch == 1)
        precondition(!guardState.permits(.standard, at: 1, observing: .idle), "nil target must not permit standard")
        precondition(!guardState.permits(.workspace("north"), at: 1, observing: .idle), "nil target must not permit workspace")

        precondition(guardState.choose(nil), "choosing nil while already nil in idle must succeed")
        precondition(guardState.target == nil && guardState.epoch == 1, "idempotent nil choose must not increment epoch")

        precondition(!guardState.choose(.workspace("west")), "unknown workspace must fail in idle")
        precondition(guardState.target == nil && guardState.epoch == 1, "failed choose must not mutate state")

        precondition(guardState.choose(.standard), "choosing standard in idle must succeed")
        precondition(guardState.target == .standard && guardState.epoch == 2)
        precondition(guardState.choose(.standard), "re-choosing standard must succeed")
        precondition(guardState.target == .standard && guardState.epoch == 2, "re-choosing same target must not increment epoch")

        precondition(!guardState.sync(.idle), "sync idle when already idle must return false")
        precondition(guardState.target == .standard && guardState.epoch == 2, "same-state sync must keep existing choice")

        precondition(guardState.permits(.standard, at: 2, observing: .idle), "matching idle standard must be permitted")
        precondition(!guardState.permits(.workspace("north"), at: 2, observing: .idle), "non-selected target must be rejected")
        precondition(!guardState.permits(.standard, at: 1, observing: .idle), "stale ticket must be rejected")
        precondition(!guardState.permits(.standard, at: 3, observing: .idle), "future ticket must be rejected")
        precondition(!guardState.permits(.standard, at: 2, observing: .unavailable), "unavailable live binding must be rejected")
        precondition(!guardState.permits(.standard, at: 2, observing: .bound("north", "gen-1")), "bound live binding must be rejected while idle")

        precondition(guardState.choose(.workspace("north")), "choosing known workspace in idle must succeed")
        precondition(guardState.target == .workspace("north") && guardState.epoch == 3)
        precondition(guardState.choose(.workspace("north")), "re-choosing same workspace must succeed")
        precondition(guardState.epoch == 3, "idempotent workspace choose must not increment epoch")
        precondition(!guardState.choose(.workspace("east")), "unknown workspace must not overwrite current choice")
        precondition(guardState.target == .workspace("north") && guardState.epoch == 3)

        precondition(guardState.permits(.workspace("north"), at: 3, observing: .idle))
        precondition(!guardState.permits(.workspace("south"), at: 3, observing: .idle))
        precondition(!guardState.permits(.standard, at: 3, observing: .idle))
        precondition(!guardState.permits(.workspace("north"), at: 3, observing: .bound("north", "gen-1")))

        precondition(guardState.choose(.workspace("south")), "switching workspace in idle must succeed")
        precondition(guardState.target == .workspace("south") && guardState.epoch == 4)

        precondition(guardState.choose(nil), "clearing choice to nil in idle must succeed")
        precondition(guardState.target == nil && guardState.epoch == 5)
        precondition(!guardState.permits(.workspace("south"), at: 5, observing: .idle))
        precondition(!guardState.permits(.workspace("south"), at: 4, observing: .idle))
    }

    private static func testBoundTransitionsAndGenerationRoll() {
        var guardState = RouteGuard(keys: ["north", "south"])

        precondition(guardState.sync(.idle))
        precondition(guardState.choose(.workspace("north")))
        precondition(guardState.epoch == 2)

        precondition(guardState.sync(.bound("north", "gen-1")), "idle to bound must change state even for same workspace key")
        precondition(guardState.binding == .bound("north", "gen-1"))
        precondition(guardState.target == .workspace("north"))
        precondition(guardState.epoch == 3)

        precondition(!guardState.permits(.workspace("north"), at: 2, observing: .idle))
        precondition(!guardState.permits(.workspace("north"), at: 2, observing: .bound("north", "gen-1")))
        precondition(!guardState.permits(.workspace("north"), at: 3, observing: .idle))
        precondition(guardState.permits(.workspace("north"), at: 3, observing: .bound("north", "gen-1")))
        precondition(!guardState.permits(.standard, at: 3, observing: .bound("north", "gen-1")))
        precondition(!guardState.permits(.workspace("south"), at: 3, observing: .bound("north", "gen-1")))

        precondition(!guardState.choose(.standard), "choose standard must fail while bound")
        precondition(!guardState.choose(.workspace("north")), "choose current workspace must fail while bound")
        precondition(!guardState.choose(.workspace("south")), "choose other workspace must fail while bound")
        precondition(!guardState.choose(.workspace("west")), "choose unknown workspace must fail while bound")
        precondition(!guardState.choose(nil), "choose nil must fail while bound")
        precondition(guardState.binding == .bound("north", "gen-1") && guardState.target == .workspace("north") && guardState.epoch == 3)

        precondition(!guardState.sync(.bound("north", "gen-1")), "identical bound state must return false")
        precondition(guardState.epoch == 3)

        precondition(guardState.sync(.bound("north", "gen-2")), "same key with new generation must switch binding")
        precondition(guardState.binding == .bound("north", "gen-2"))
        precondition(guardState.target == .workspace("north"))
        precondition(guardState.epoch == 4)
        precondition(!guardState.permits(.workspace("north"), at: 3, observing: .bound("north", "gen-1")))
        precondition(!guardState.permits(.workspace("north"), at: 4, observing: .bound("north", "gen-1")))
        precondition(!guardState.permits(.workspace("north"), at: 3, observing: .bound("north", "gen-2")))
        precondition(guardState.permits(.workspace("north"), at: 4, observing: .bound("north", "gen-2")))

        precondition(guardState.sync(.bound("south", "gen-2")), "switching bound key must update target and epoch")
        precondition(guardState.binding == .bound("south", "gen-2"))
        precondition(guardState.target == .workspace("south"))
        precondition(guardState.epoch == 5)
        precondition(!guardState.permits(.workspace("north"), at: 5, observing: .bound("south", "gen-2")))
        precondition(guardState.permits(.workspace("south"), at: 5, observing: .bound("south", "gen-2")))

        precondition(guardState.sync(.idle), "bound to idle must clear target and increment epoch")
        precondition(guardState.binding == .idle && guardState.target == nil && guardState.epoch == 6)
        precondition(!guardState.permits(.workspace("south"), at: 6, observing: .idle))
    }

    private static func testInvalidBoundFallbackToUnavailable() {
        var guardState = RouteGuard(keys: ["north", "south"])

        precondition(guardState.sync(.idle))
        precondition(guardState.choose(.standard))
        precondition(guardState.epoch == 2)

        precondition(guardState.sync(.bound("unknown", "gen-1")), "unknown bound key from idle must transition to unavailable")
        precondition(guardState.binding == .unavailable)
        precondition(guardState.target == nil)
        precondition(guardState.epoch == 3)
        precondition(!guardState.permits(.standard, at: 3, observing: .unavailable))
        precondition(!guardState.permits(.standard, at: 3, observing: .bound("unknown", "gen-1")))

        precondition(guardState.sync(.bound("north", "gen-1")))
        precondition(guardState.epoch == 4)

        precondition(guardState.sync(.bound("north", "")), "empty generation from bound must transition to unavailable")
        precondition(guardState.binding == .unavailable)
        precondition(guardState.target == nil)
        precondition(guardState.epoch == 5)
        precondition(!guardState.sync(.unavailable), "already unavailable after fallback")
        precondition(!guardState.sync(.bound("unknown", "")), "repeated invalid bound remains unavailable without change")
        precondition(guardState.epoch == 5)

        precondition(guardState.sync(.bound("south", "gen-9")))
        precondition(guardState.epoch == 6)
        precondition(guardState.sync(.unavailable), "bound to unavailable must clear target and increment epoch")
        precondition(guardState.binding == .unavailable && guardState.target == nil && guardState.epoch == 7)
    }

    private static func testEmptyAndDuplicateKeyInitialization() {
        var emptyGuard = RouteGuard(keys: [])
        precondition(!emptyGuard.sync(.bound("north", "gen-1")), "empty keys must treat every bound key as unknown")
        precondition(emptyGuard.sync(.idle))
        precondition(!emptyGuard.choose(.workspace("north")), "empty keys must reject workspace choice")
        precondition(emptyGuard.choose(.standard), "empty keys must still allow standard in idle")
        precondition(emptyGuard.permits(.standard, at: 2, observing: .idle))
        precondition(emptyGuard.choose(nil))
        precondition(emptyGuard.target == nil && emptyGuard.epoch == 3)

        var duplicateGuard = RouteGuard(keys: ["north", "north", "south"])
        precondition(duplicateGuard.sync(.bound("north", "gen-1")))
        precondition(duplicateGuard.target == .workspace("north") && duplicateGuard.epoch == 1)
        precondition(duplicateGuard.permits(.workspace("north"), at: 1, observing: .bound("north", "gen-1")))
    }

    private static func testValueSemanticsAndTypeConformances() {
        var original = RouteGuard(keys: ["north", "south"])
        precondition(original.sync(.idle))
        precondition(original.choose(.standard))

        var replica = original
        precondition(replica.sync(.bound("north", "gen-1")))

        precondition(original.binding == .idle && original.target == .standard && original.epoch == 2)
        precondition(original.permits(.standard, at: 2, observing: .idle))
        precondition(replica.binding == .bound("north", "gen-1") && replica.target == .workspace("north") && replica.epoch == 3)
        precondition(replica.permits(.workspace("north"), at: 3, observing: .bound("north", "gen-1")))

        let targetSet: Set<RouteTarget> = [
            .standard,
            .standard,
            .workspace("north"),
            .workspace("north"),
            .workspace("south")
        ]
        precondition(targetSet.count == 3, "RouteTarget Hashable must deduplicate equal cases")
        precondition(targetSet.contains(.standard))
        precondition(targetSet.contains(.workspace("north")))
        precondition(targetSet.contains(.workspace("south")))
        precondition(RouteTarget.standard != .workspace("standard"))

        precondition(RouteBinding.unavailable != .idle)
        precondition(RouteBinding.bound("north", "gen-1") == .bound("north", "gen-1"))
        precondition(RouteBinding.bound("north", "gen-1") != .bound("north", "gen-2"))
        precondition(RouteBinding.bound("north", "gen-1") != .bound("south", "gen-1"))
    }
}
