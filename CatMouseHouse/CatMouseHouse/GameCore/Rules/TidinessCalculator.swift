import Foundation

/// FR-008: tidiness = 1 - (messy weight / total weight), always in 0…1.
/// Ruined chores join the messy side once US2 lands (their weights are
/// passed in as extra terms so this file needs no Chore dependency).
public enum TidinessCalculator {

    public static func tidiness(objects: [MessableObject],
                                ruinedChoreWeight: Double = 0,
                                totalChoreWeight: Double = 0) -> Double {
        let totalObjectWeight = objects.reduce(0) { $0 + $1.tidinessWeight }
        let messyWeight = objects.filter(\.isMessy).reduce(0) { $0 + $1.tidinessWeight }

        let total = totalObjectWeight + totalChoreWeight
        guard total > 0 else { return 1.0 }

        let messy = messyWeight + ruinedChoreWeight
        let value = 1.0 - messy / total
        return min(max(value, 0.0), 1.0)
    }
}
