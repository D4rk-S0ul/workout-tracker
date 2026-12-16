import Foundation

#if canImport(SwiftUI)
import SwiftUI
#endif

/// The iOS app shell. SwiftUI views live here and are iOS-only; this file
/// compiles on Linux too (SwiftUI references are conditionally compiled out).
public struct WorkoutApp {
    public init() {}

    #if canImport(SwiftUI)
    @MainActor
    public var body: some View {
        Text("WorkoutTracker")
    }
    #endif
}
