import SwiftUI

@main
struct DialinApp: App {
    @StateObject private var store = ShotStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
        }
    }
}
