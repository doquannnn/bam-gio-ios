import SwiftUI

@main
struct BamGioApp: App {
    @State private var model = WorkoutModel()

    var body: some Scene {
        WindowGroup {
            TimerScreen(model: model)
                .preferredColorScheme(.dark)
        }
    }
}
