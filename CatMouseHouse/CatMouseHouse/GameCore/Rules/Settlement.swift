import Foundation

/// FR-010/FR-012: called when the countdown hits zero.
/// Cat wins iff tidiness >= threshold AND every chore is done; mouse wins
/// otherwise. Cheese is NOT a victory path (FR-011, invariant I3) — nothing
/// in here even looks at the cheese count except for the stats readout.
/// Where the mouse happens to be standing (even banished outside) does not
/// affect the verdict; only the state of the house does.
public enum Settlement {

    public static func settle(state: MatchState,
                              config: BalanceConfig,
                              choresCompleted: Int = 0,
                              choresTotal: Int = 0) -> MatchResult {
        let tidinessOK = state.tidiness >= config.tidinessThreshold
        let choresOK = choresCompleted >= choresTotal // vacuously true when none assigned
        let winner: Faction = (tidinessOK && choresOK) ? .cat : .mouse

        return MatchResult(
            winner: winner,
            finalTidiness: state.tidiness,
            choresCompleted: choresCompleted,
            choresTotal: choresTotal,
            cheeseEaten: state.cheeseEatenCount,
            mouseCaughtCount: state.mouseCaughtCount
        )
    }
}
