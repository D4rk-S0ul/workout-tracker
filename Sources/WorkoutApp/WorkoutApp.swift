import Foundation

#if canImport(SwiftUI)
  import SwiftUI

  /// The iOS app entry point (xtool.yml `product: WorkoutApp`). SwiftUI, GRDB and
  /// store references are conditionally compiled so this file also compiles on
  /// Linux, where the package builds and tests run (spec §0).
  @main
  struct WorkoutTrackerApp: App {
    @StateObject private var model = PlanShellModel()

    var body: some Scene {
      WindowGroup {
        RootView(model: model)
      }
    }
  }
#else
  /// Linux build placeholder: the package's app module compiles to nothing here.
  public struct WorkoutApp {
    public init() {}
  }
#endif