import Foundation

func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else { fatalError(message) }
}
let epoch = Date(timeIntervalSince1970: 1_000_000)
let config = WorkoutConfig()
check(config.phases.count == 24, "Default schedule includes prep, sets and rests")
check(config.phases.last!.end == 625, "Default duration matches web schedule")
var session = WorkoutSession(config: config, now: epoch)
check(session.phase(at: epoch.addingTimeInterval(10))?.kind == .work, "Exact boundary enters next phase")
check(session.elapsed(at: epoch.addingTimeInterval(500)) == 500, "No ticks needed while suspended")
session.pause(at: epoch.addingTimeInterval(42))
check(session.phase(at: epoch.addingTimeInterval(100))?.kind == .restSet, "Pause synchronizes phase")
check(session.elapsed(at: epoch.addingTimeInterval(100)) == 42, "Pause freezes time")
session.resume(at: epoch.addingTimeInterval(100))
check(session.elapsed(at: epoch.addingTimeInterval(110)) == 52, "Resume excludes pause duration")
let restored = try JSONDecoder().decode(WorkoutSession.self, from: JSONEncoder().encode(session))
check(restored.elapsed(at: epoch.addingTimeInterval(110)) == 52, "Relaunch preserves timestamps")
session.skip(at: epoch.addingTimeInterval(110))
check(session.elapsed(at: epoch.addingTimeInterval(110)) == 55, "Skip enters next work phase")
session.pause(at: epoch.addingTimeInterval(111))
session.skip(at: epoch.addingTimeInterval(120))
check(session.startedAt == nil && session.accumulated == 85, "Skip while paused stays paused")
session.resume(at: epoch.addingTimeInterval(200))
check(session.phase(at: epoch.addingTimeInterval(1000)) == nil, "Completion after background jump")
check(session.remaining(at: epoch.addingTimeInterval(1000)) == 0, "Never count below zero")
check(session.finishDate == epoch.addingTimeInterval(740), "Finish date is when time ran out, not now")
var pausedSession = session
pausedSession.pause(at: epoch.addingTimeInterval(300))
check(pausedSession.finishDate == nil, "Paused workout has no finish date")
let short = WorkoutConfig(reps: 1, sets: 1, work: 1, restSet: 0, restRep: 0, prep: 0)
check(short.phases.count == 1 && short.phases.last!.end == 1, "Zero-length rests omitted")
check(WorkoutConfig(reps: -1, sets: 999, work: 0).normalized.reps == 1, "Configuration clamps invalid values")

var cueTracker = CountdownCueTracker()
let cueSession = WorkoutSession(config: WorkoutConfig(reps: 1, sets: 2, work: 5,
                                                       restSet: 5, restRep: 0, prep: 0), now: epoch)
check(!cueTracker.shouldPlay(for: cueSession, at: epoch.addingTimeInterval(1), enabled: true), "No cue before final three seconds")
check(cueTracker.shouldPlay(for: cueSession, at: epoch.addingTimeInterval(2), enabled: true), "Cue at three seconds")
check(!cueTracker.shouldPlay(for: cueSession, at: epoch.addingTimeInterval(2.2), enabled: true), "No duplicate cue in same second")
check(cueTracker.shouldPlay(for: cueSession, at: epoch.addingTimeInterval(3), enabled: true), "Cue at two seconds")
check(cueTracker.shouldPlay(for: cueSession, at: epoch.addingTimeInterval(4), enabled: true), "Cue at one second")
check(cueTracker.shouldPlay(for: cueSession, at: epoch.addingTimeInterval(7), enabled: true), "Rest phase also gets countdown cue")
check(!cueTracker.shouldPlay(for: cueSession, at: epoch.addingTimeInterval(8), enabled: false), "Zero volume disables cue")
let cueOffsets = cueSession.countdownCueOffsets(at: epoch)
check(cueOffsets == [2, 3, 4, 7, 8, 9, 12, 13, 14],
      "Background audio timeline includes 3-2-1 for every phase")
var shortCueSession = WorkoutSession(config: WorkoutConfig(reps: 1, sets: 1, work: 2,
                                                             restSet: 0, restRep: 0, prep: 0), now: epoch)
check(shortCueSession.countdownCueOffsets(at: epoch) == [1],
      "Short phase starts only the number of ticks that fit")
shortCueSession.pause(at: epoch)
check(shortCueSession.countdownCueOffsets(at: epoch).isEmpty, "Paused workout has no background cues")
check(workoutTime(3601) == "1:00:01", "Hour display")


let liveSession = WorkoutSession(config: config, now: epoch)
let prepDisplay = liveSession.phaseDisplay(at: epoch.addingTimeInterval(9))!
check(prepDisplay.kind == .prep && prepDisplay.end == epoch.addingTimeInterval(10), "Prep has its own deadline")
let workDisplay = liveSession.phaseDisplay(at: epoch.addingTimeInterval(10))!
check(workDisplay.rep == 1 && workDisplay.set == 1 && workDisplay.end == epoch.addingTimeInterval(40), "First work phase countdown excludes rest")
check(workDisplay.end == liveSession.phaseDisplay(at: epoch.addingTimeInterval(15))!.end, "Timer deadline is stable across ticks")
let restDisplay = liveSession.phaseDisplay(at: epoch.addingTimeInterval(40))!
check(restDisplay.isRest && restDisplay.end == epoch.addingTimeInterval(55), "Rest has its own 15-second countdown")
let nextSet = liveSession.phaseDisplay(at: epoch.addingTimeInterval(55))!
check(nextSet.rep == 1 && nextSet.set == 2, "Next set increments on exact boundary")
let repRest = liveSession.phaseDisplay(at: epoch.addingTimeInterval(175))!
check(repRest.kind == .restRep && repRest.rep == 1 && repRest.set == 4, "Between-rep rest retains completed rep")
let nextRep = liveSession.phaseDisplay(at: epoch.addingTimeInterval(235))!
check(nextRep.rep == 2 && nextRep.set == 1 && nextRep.end == epoch.addingTimeInterval(265), "New rep resets set number")
var frozen = liveSession
frozen.pause(at: epoch.addingTimeInterval(20))
check(frozen.phaseDisplay(at: epoch.addingTimeInterval(100))!.pausedRemaining == 20, "Paused phase time excludes paused wall time")
frozen.resume(at: epoch.addingTimeInterval(100))
check(frozen.phaseDisplay(at: epoch.addingTimeInterval(105))!.end == epoch.addingTimeInterval(120), "Resume shifts the phase deadline")
frozen.skip(at: epoch.addingTimeInterval(105))
check(frozen.phaseDisplay(at: epoch.addingTimeInterval(105))!.end == epoch.addingTimeInterval(120), "Skip starts a full rest phase immediately")
check(liveSession.phaseDisplay(at: epoch.addingTimeInterval(625)) == nil, "No stale phase after completion")
let payload = try JSONEncoder().encode(nextRep)
check(payload.count < 1024, "Phase payload remains far below ActivityKit budget")
let decodedPhase = try JSONDecoder().decode(WorkoutPhaseDisplay.self, from: payload)
check(decodedPhase == nextRep, "Phase payload round trip")
// Giao diện app theo PWA theme.js: pha nghỉ hiển thị hiệp sắp tập, khớp dòng "Next".
let uiPhases = config.phases
let restSetPhase = uiPhases.first { $0.kind == .restSet }!
check(config.repSetDescription(for: restSetPhase, in: uiPhases) == "Rep 1/3 · Set 2/4", "Rest shows upcoming set")
check(uiPhases.nextDescription(after: restSetPhase) == "Work · Rep 1 · Set 2", "Next line after set rest")
let restRepPhase = uiPhases.first { $0.kind == .restRep }!
check(config.repSetDescription(for: restRepPhase, in: uiPhases) == "Rep 2/3 · Set 1/4", "Rep rest shows upcoming rep")
check(uiPhases.nextDescription(after: uiPhases[0]) == "Work · Rep 1 · Set 1", "Prep leads to first set")
check(uiPhases.nextDescription(after: uiPhases.last!) == "End of workout", "Last phase ends workout")
let workBeforeRest = uiPhases[1]
check(workBeforeRest.kind == .work && uiPhases.nextDescription(after: workBeforeRest) == "Rest Between Sets", "Work leads to rest label")
check(WorkoutPhaseKind.allCases.allSatisfy { WorkoutPhaseKind(title: $0.title) == $0 }, "Phase kind round-trips title")
check(WorkoutPhaseKind(title: "Chuẩn bị") == .prep && WorkoutPhaseKind(title: "Nghỉ giữa hiệp") == .restSet
      && WorkoutPhaseKind(title: "Nghỉ giữa rep") == .restRep && WorkoutPhaseKind(title: "Tập") == .work,
      "Legacy Vietnamese Live Activity payloads still decode")
check(nextRep.position == "Rep 2/3 · Set 1/4" && nextRep.compactPosition == "R2 S1", "Live Activity position labels")
check(WorkoutConfig(reps: 1, sets: 1, work: 20).structureDescription == "Each rep has 1 set × 20s.", "Singular set wording")
check(WorkoutConfig(restRep: 30).phases.last!.end == 565, "Design sample totals 9:25")
check(config.structureDescription == "Each rep has 4 sets × 30s, 15s rest between sets. After each rep, rest 60s before the next one.", "Structure note matches PWA")
check(config.totalSets == 12, "Total sets")
print("Native workout tests passed")
