import ActivityKit
import Foundation

struct WorkoutAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var start: Date
        var end: Date
        var pausedRemaining: TimeInterval?
        var finished: Bool
        // Optional so existing activities from the total-only app still decode.
        var phase: WorkoutPhaseDisplay? = nil
    }
    let sessionID: UUID
    let structure: String
}
