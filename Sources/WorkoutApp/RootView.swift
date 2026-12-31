import Foundation

#if canImport(SwiftUI)
  import SwiftUI

  /// Three-tab app shell: Today / Log / Plan (approved Layout A).
  struct RootView: View {
    @ObservedObject var model: AppShellModel

    var body: some View {
      Group {
        if let storeError = model.storeError, model.plans.isEmpty {
          ContentUnavailableView(
            "Local database error",
            systemImage: "exclamationmark.triangle",
            description: Text(storeError)
          )
        } else {
          TabView(selection: $model.selectedTab) {
            TodayView(model: model)
              .tabItem { Label("Today", systemImage: "calendar") }
              .tag(AppTab.today)
            LogView(model: model)
              .tabItem { Label("Log", systemImage: "list.bullet") }
              .tag(AppTab.log)
            PlanView(model: model)
              .tabItem { Label("Plan", systemImage: "list.bullet.rectangle") }
              .tag(AppTab.plan)
          }
          .tint(.orange)
          .alert(
            "Something went wrong",
            isPresented: Binding(
              get: { model.alertMessage != nil },
              set: { if !$0 { model.alertMessage = nil } }
            )
          ) {
            Button("OK", role: .cancel) { model.alertMessage = nil }
          } message: {
            Text(model.alertMessage ?? "")
          }
        }
      }
      .task {
        model.refreshAll()
      }
    }
  }
#endif
