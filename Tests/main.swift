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
// MARK: Siri: câu nói → cấu hình. Trong câu nói hiệp/set là vòng ngoài, rep là đoạn tập.
func expectSpoken(_ text: String, _ expected: SpokenWorkout, _ file: StaticString = #file, line: UInt = #line) {
    let got = SpokenWorkout(parsing: text)
    check(got == expected, "Spoken \"\(text)\" → \(got), expected \(expected) (line \(line))")
}
expectSpoken("3 hiệp 6 rep, mỗi rep 30 giây, nghỉ giữa hiệp 10 giây",
             SpokenWorkout(sets: 3, repsPerSet: 6, secondsPerRep: 30, restBetweenSets: 10))
expectSpoken("3 hiệp 6 rep mỗi rep 30 giây nghỉ giữa hiệp 10 giây",
             SpokenWorkout(sets: 3, repsPerSet: 6, secondsPerRep: 30, restBetweenSets: 10))
expectSpoken("Thiết lập 3 hiệp, mỗi hiệp 6 rep, mỗi rep 30 giây, nghỉ giữa hiệp 10 giây và bắt đầu",
             SpokenWorkout(sets: 3, repsPerSet: 6, secondsPerRep: 30, restBetweenSets: 10))
expectSpoken("4 hiệp 8 rep, mỗi rep 20 giây, nghỉ giữa các rep 10 giây, nghỉ giữa hiệp 1 phút",
             SpokenWorkout(sets: 4, repsPerSet: 8, secondsPerRep: 20, restBetweenSets: 60, restBetweenReps: 10))
expectSpoken("5 hiệp 10 rep 45 giây nghỉ 15 giây",
             SpokenWorkout(sets: 5, repsPerSet: 10, secondsPerRep: 45, restBetweenSets: 15))
expectSpoken("2 hiệp, 6 rep 40 giây, nghỉ 10 giây giữa các rep, nghỉ giữa hiệp 1,5 phút, chuẩn bị 5 giây",
             SpokenWorkout(sets: 2, repsPerSet: 6, secondsPerRep: 40, restBetweenSets: 90,
                           restBetweenReps: 10, getReady: 5))
expectSpoken("ba hiệp sáu rep, mỗi rep ba mươi giây", SpokenWorkout(sets: 3, repsPerSet: 6, secondsPerRep: 30))
expectSpoken("hai hiệp mười rep, mỗi rep bốn mươi lăm giây, nghỉ giữa hiệp mười lăm giây",
             SpokenWorkout(sets: 2, repsPerSet: 10, secondsPerRep: 45, restBetweenSets: 15))
expectSpoken("2 sets of 5 reps, forty five seconds each", SpokenWorkout(sets: 2, repsPerSet: 5, secondsPerRep: 45))
expectSpoken("3 hiệp, nghỉ sau mỗi hiệp 20 giây", SpokenWorkout(sets: 3, restBetweenSets: 20))
expectSpoken("nghỉ sau hiệp 20 giây", SpokenWorkout(restBetweenSets: 20))
expectSpoken("tập 8 vòng, mỗi vòng 20 giây, nghỉ 10 giây",
             SpokenWorkout(sets: 8, secondsPerRep: 20, restBetweenSets: 10))
expectSpoken("3 sets of 6 reps, 30 seconds each, 10 seconds rest between sets",
             SpokenWorkout(sets: 3, repsPerSet: 6, secondsPerRep: 30, restBetweenSets: 10))
expectSpoken("3 sets of 6 reps 30 seconds each 10 seconds rest between sets",
             SpokenWorkout(sets: 3, repsPerSet: 6, secondsPerRep: 30, restBetweenSets: 10))
expectSpoken("Start 4 rounds of 8 reps, work 20 seconds, rest 10 seconds between reps and 1 minute between rounds",
             SpokenWorkout(sets: 4, repsPerSet: 8, secondsPerRep: 20, restBetweenSets: 60, restBetweenReps: 10))
expectSpoken("three sets of ten reps, 30s on, 15s rest, 5 second countdown",
             SpokenWorkout(sets: 3, repsPerSet: 10, secondsPerRep: 30, restBetweenSets: 15, getReady: 5))
expectSpoken("6 reps of 30 seconds with a 10 second break between reps",
             SpokenWorkout(repsPerSet: 6, secondsPerRep: 30, restBetweenReps: 10))
expectSpoken("Start a workout", SpokenWorkout())
expectSpoken("bắt đầu 30 cái", SpokenWorkout())
check(SpokenWorkout(parsing: "Start a workout").isEmpty, "Nothing understood stays empty")

// Áp vào cấu hình đã lưu: chỉ đổi phần được nói, tên ngược của app nằm ở đây.
let spokenConfig = SpokenWorkout(parsing: "3 hiệp 6 rep, mỗi rep 30 giây, nghỉ giữa hiệp 10 giây").applied(to: WorkoutConfig())
check(spokenConfig == WorkoutConfig(reps: 3, sets: 6, work: 30, restSet: 15, restRep: 10, prep: 10),
      "Spoken sets are the app's outer reps; unspoken rest and prep keep saved values")
check(spokenConfig.spokenSummary == "3 sets of 6 reps, 30s each, 15s rest between reps, 10s rest between sets, 10s to get ready. Total 13:15.",
      "Siri summary uses spoken wording: \(spokenConfig.spokenSummary)")
check(SpokenWorkout(sets: 0, repsPerSet: 500, secondsPerRep: 0).applied(to: WorkoutConfig()) == WorkoutConfig(reps: 1, sets: 99, work: 1),
      "Out-of-range spoken values are clamped")
check(SpokenWorkout(sets: 2, secondsPerRep: 40).merging(SpokenWorkout(sets: 5, getReady: 0))
      == SpokenWorkout(sets: 5, secondsPerRep: 40, getReady: 0), "Explicit Siri values override parsed text")
check(WorkoutConfig(reps: 1, sets: 1, work: 20, prep: 0).spokenSummary == "1 set of 1 rep, 20s each. Total 0:20.",
      "Summary skips rests that never happen")
print("Native workout tests passed")
