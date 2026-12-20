import SwiftUI

@main
struct UnhookedApp: App {
    init() {
        // Finish Apple tips that complete while the app is closed or later (Ask to Buy).
        TipJar.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
