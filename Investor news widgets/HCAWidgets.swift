import SwiftUI
import WidgetKit

@main
struct HCAWidgets: WidgetBundle {
    var body: some Widget {
        NextPresentationWidget()
        LatestWidget()
        RadarWidget()
        LiveEventActivity()
    }
}
