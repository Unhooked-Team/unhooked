import SwiftUI

@main
struct UnhookedApp: App {
    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "videoCallLayout") {
                VideoCallPrototype()
            } else {
                ContentView()
            }
            #else
            ContentView()
            #endif
        }
    }
}
