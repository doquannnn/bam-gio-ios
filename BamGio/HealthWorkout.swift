import Foundation
import HealthKit

/// Owns a real, user-authorized workout, with no permission to read health data.
/// Only the workout itself is saved; sensor/heart-rate collection is disabled.
@MainActor
final class HealthWorkout: NSObject, HKWorkoutSessionDelegate, HKLiveWorkoutBuilderDelegate {
    private let healthStore = HKHealthStore()
    private(set) var active: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private var stopping: CheckedContinuation<Void, Error>?
    var onFailure: ((String) -> Void)?

    enum Failure: LocalizedError {
        case unavailable, permissionDenied
        var errorDescription: String? {
            switch self {
            case .unavailable: return "This device doesn’t support Health workout sessions."
            case .permissionDenied: return "Allow Bấm Giờ to write Workouts in Health so it can track each set while your iPhone is locked."
            }
        }
    }

    func authorize() async throws {
        guard HKHealthStore.isHealthDataAvailable() else { throw Failure.unavailable }
        let workout = HKObjectType.workoutType()
        try await healthStore.requestAuthorization(toShare: [workout], read: [])
        guard healthStore.authorizationStatus(for: workout) == .sharingAuthorized else {
            throw Failure.permissionDenied
        }
    }

    private func attach(_ session: HKWorkoutSession) {
        active = session
        session.delegate = self
        let builder = session.associatedWorkoutBuilder()
        self.builder = builder
        builder.delegate = self
        let source = HKLiveWorkoutDataSource(healthStore: healthStore,
                                            workoutConfiguration: session.workoutConfiguration)
        for type in source.typesToCollect { source.disableCollection(for: type) }
        builder.dataSource = source
    }

    func begin(at date: Date) async throws {
        guard active == nil else { return }
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .functionalStrengthTraining
        configuration.locationType = .indoor
        let session = try HKWorkoutSession(healthStore: healthStore, configuration: configuration)
        attach(session)
        session.startActivity(with: date)
        do {
            try await builder?.beginCollection(at: date)
        } catch {
            session.end()
            builder?.discardWorkout()
            active = nil
            builder = nil
            throw error
        }
    }

    func recover() async throws -> Bool {
        if active != nil { return true }
        guard HKHealthStore.isHealthDataAvailable(),
              healthStore.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized else { return false }
        guard let session = try await healthStore.recoverActiveWorkoutSession() else { return false }
        guard session.state == .running || session.state == .paused || session.state == .prepared else {
            session.end()
            return false
        }
        attach(session)
        return true
    }

    func pause() {
        guard active?.state == .running else { return }
        active?.pause()
    }

    func resume() {
        guard active?.state == .paused else { return }
        active?.resume()
    }

    func finish(at date: Date, save: Bool) async throws {
        guard let session = active, let builder else { return }
        defer {
            session.end()
            self.active = nil
            self.builder = nil
        }
        if session.state != .stopped && session.state != .ended {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                stopping = continuation
                session.stopActivity(with: date)
            }
        }
        try await builder.endCollection(at: date)
        if save {
            _ = try await builder.finishWorkout()
        } else {
            builder.discardWorkout()
        }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession,
                                    didChangeTo toState: HKWorkoutSessionState,
                                    from fromState: HKWorkoutSessionState, date: Date) {
        Task { @MainActor in
            guard self.active === workoutSession else { return }
            if toState == .stopped || toState == .ended {
                if let pending = self.stopping {
                    self.stopping = nil
                    pending.resume()
                } else {
                    self.onFailure?("The background workout ended. Open the app to continue.")
                }
            }
        }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        Task { @MainActor in
            guard self.active === workoutSession else { return }
            if let pending = self.stopping {
                self.stopping = nil
                pending.resume(throwing: error)
            } else {
                self.active = nil
                self.builder = nil
                self.onFailure?("The background workout was interrupted: \(error.localizedDescription)")
            }
        }
    }

    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}
    nonisolated func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder,
                                    didCollectDataOf collectedTypes: Set<HKSampleType>) {}
}
