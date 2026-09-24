import ActivityKit
import Foundation

struct WorkoutAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var start: Date
        var end: Date
        var pausedRemaining: TimeInterval?
        var finished: Bool
    }
    let sessionID: UUID
    let structure: String
}
