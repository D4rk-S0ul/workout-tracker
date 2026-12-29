import Foundation

#if canImport(SwiftUI)
  import SwiftUI

  /// Stage-0 navigation: plan list → plan detail (user decision 2026-12-29).
  struct RootView: View {
    @ObservedObject var model: PlanShellModel

    var body: some View {
      NavigationStack {
        Group {
          if let storeError = model.storeError {
            ContentUnavailableView(
              "Local database error",
              systemImage: "exclamationmark.triangle",
              description: Text(storeError)
            )
          } else {
            PlanListView(model: model)
          }
        }
        .navigationTitle("Plans")
      }
      .task {
        model.refreshPlans()
      }
    }
  }
#endif