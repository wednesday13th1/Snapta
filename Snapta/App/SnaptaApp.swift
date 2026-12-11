import SwiftUI

@main
struct SnaptaApp: App {
    var body: some Scene {
        WindowGroup {
            Group {
                #if DEBUG
                if Bundle.main.bundleIdentifier == "com.snapta.uiqa", ProcessInfo.processInfo.environment["SNAPTA_COPY_REVIEW"] == "1" {
                    CopyReviewHost()
                } else { ContentView() }
                #else
                ContentView()
                #endif
            }.preferredColorScheme(.light)
        }
    }
}
