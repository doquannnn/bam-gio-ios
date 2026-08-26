import SwiftUI
import WidgetKit

/// Điểm vào của extension. Chỉ có Live Activity — app không có widget màn hình
/// chính, nên bundle này đúng một thành viên.
@main
struct BamGioWidgetBundle: WidgetBundle {
    var body: some Widget {
        WorkoutLiveActivity()
    }
}
