import SwiftUI

// Keeps the same SwiftUI sources compiling on iOS and macOS (the macOS build
// doubles as a type-check of the whole app without the iOS SDK, and is the
// seed of a future Mac version).
extension View {
    /// `navigationBarTitleDisplayMode(.inline)` where it exists; no-op elsewhere.
    func inlineNavigationTitle() -> some View {
        #if os(iOS)
        return navigationBarTitleDisplayMode(.inline)
        #else
        return self
        #endif
    }
}
