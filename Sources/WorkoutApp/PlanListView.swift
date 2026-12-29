import Foundation

#if canImport(SwiftUI)
  import SwiftUI
  import WorkoutCore
  import WorkoutStore

  /// The plan list: stored plans, the create action, and navigation into a plan.
  struct PlanListView: View {
    @ObservedObject var model: PlanShellModel
    @State private var showingNewPlan = false

    var body: some View {
      List {
        ForEach(model.plans, id: \.id) { stored in
          NavigationLink {
            PlanDetailView(storedPlan: stored)
          } label: {
            VStack(alignment: .leading, spacing: 2) {
              Text(stored.plan.name)
              Text(weekSummary(stored.plan))
                .font(.caption)
                .foregroundStyle(.secondary)
            }
          }
        }
      }
      .overlay {
        if model.plans.isEmpty && !model.isLoadingPlans && model.storeError == nil {
          ContentUnavailableView(
            "No plans yet",
            systemImage: "figure.strengthtraining.traditional",
            description: Text("Create a plan to get started.")
          )
        }
      }
      .toolbar {
        Button {
          showingNewPlan = true
        } label: {
          Label("New plan", systemImage: "plus")
        }
      }
      .sheet(isPresented: $showingNewPlan) {
        NewPlanSheet { name in
          model.createPlan(named: name)
        }
      }
    }

    private func weekSummary(_ plan: Plan) -> String {
      let weeks = plan.weeks.count
      return "\(weeks) week\(weeks == 1 ? "" : "s")"
    }
  }

  /// Minimal create flow: a name; the app builds the starter skeleton.
  struct NewPlanSheet: View {
    var onCreate: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""

    var body: some View {
      VStack(alignment: .leading, spacing: 16) {
        Text("New plan")
          .font(.headline)
        TextField("Plan name", text: $name)
          .textFieldStyle(.roundedBorder)
          .submitLabel(.done)
        HStack {
          Spacer()
          Button("Cancel", role: .cancel) { dismiss() }
          Button("Create") {
            onCreate(name)
            dismiss()
          }
          .buttonStyle(.borderedProminent)
          .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
      }
      .padding()
      .presentationDetents([.medium])
    }
  }
#endif