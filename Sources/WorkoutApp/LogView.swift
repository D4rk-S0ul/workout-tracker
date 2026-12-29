import Foundation

#if canImport(SwiftUI)
  import SwiftUI
  import WorkoutCore

  struct LogView: View {
    @ObservedObject var model: AppShellModel

    var body: some View {
      NavigationStack {
        Group {
          if model.activePlan == nil {
            ContentUnavailableView(
              "No active plan",
              systemImage: "list.bullet.rectangle",
              description: Text("Activate a plan in Plan to see its sessions here.")
            )
          } else {
            List {
              Section {
                ForEach(model.activeLogs, id: \.id) { log in
                  NavigationLink {
                    SessionLogDetailView(log: log)
                  } label: {
                    LogRow(log: log)
                  }
                }
              } header: {
                HStack {
                  Text("Current Plan")
                  Spacer()
                  Text(ShellFormatting.sessionCountText(model.activeLogs.count))
                }
              }
            }
          }
        }
        .navigationTitle("Log")
        .toolbar {
          ToolbarItem(placement: .topBarTrailing) {
            NavigationLink {
              ArchivedLogsView(model: model)
            } label: {
              Image(systemName: "archivebox")
            }
            .accessibilityLabel("Archived Logs")
          }
        }
      }
    }
  }

  struct LogRow: View {
    let log: SessionLog

    var body: some View {
      VStack(alignment: .leading, spacing: 2) {
        Text(log.dayName)
        Text(
          "\(ShellFormatting.logDate(log.startedAt)) · \(ShellFormatting.logSetCount(log)) set\(ShellFormatting.logSetCount(log) == 1 ? "" : "s")"
        )
        .font(.caption)
        .foregroundStyle(.secondary)
      }
    }
  }

  struct SessionLogDetailView: View {
    let log: SessionLog

    var body: some View {
      List {
        Section {
          VStack(alignment: .leading, spacing: 2) {
            Text("\(ShellFormatting.logDateAndTime(log.startedAt))")
              .font(.headline)
            Text("Week \(log.weekNumber) · \(log.dayName)")
              .font(.subheadline)
              .foregroundStyle(.secondary)
          }
          .padding(.vertical, 2)
        }
        ForEach(Array(log.exercises.enumerated()), id: \.offset) { _, exercise in
          Section(exercise.lift) {
            ForEach(Array(exercise.sets.enumerated()), id: \.offset) { setIndex, set in
              HStack {
                Text("Set \(setIndex + 1)")
                Spacer()
                Text(
                  "\(ShellFormatting.numberText(set.targetKg)) kg · \(set.targetReps) reps · \(ShellFormatting.restText(seconds: set.targetRestSeconds)) rest"
                )
                .font(.subheadline)
                .foregroundStyle(.secondary)
              }
            }
          }
        }
      }
      .navigationTitle(log.dayName)
      .navigationBarTitleDisplayMode(.inline)
    }
  }

  struct ArchivedLogsView: View {
    @ObservedObject var model: AppShellModel

    var body: some View {
      Group {
        if model.archivedPlans.isEmpty {
          ContentUnavailableView(
            "No archived logs",
            systemImage: "archivebox",
            description: Text("Archived plans and their sessions appear here.")
          )
        } else {
          List {
            Section {
              ForEach(model.archivedPlans, id: \.id) { stored in
                let planLogs = model.logs(forPlan: stored.id)
                NavigationLink {
                  ArchivedPlanLogsView(planName: stored.plan.name, logs: planLogs)
                } label: {
                  VStack(alignment: .leading, spacing: 2) {
                    Text(stored.plan.name)
                    Text(archivedSubtitle(planLogs))
                      .font(.caption)
                      .foregroundStyle(.secondary)
                  }
                }
              }
            } header: {
              HStack {
                Text("Archived Plans")
                Spacer()
                Text("\(model.archivedPlans.count) plan\(model.archivedPlans.count == 1 ? "" : "s")")
              }
            }
          }
        }
      }
      .navigationTitle("Archived Logs")
      .navigationBarTitleDisplayMode(.inline)
    }

    private func archivedSubtitle(_ logs: [SessionLog]) -> String {
      guard let last = logs.last else { return "No sessions" }
      return "\(ShellFormatting.sessionCountText(logs.count)) · last \(ShellFormatting.logDate(last.startedAt))"
    }
  }

  struct ArchivedPlanLogsView: View {
    let planName: String
    let logs: [SessionLog]

    var body: some View {
      Group {
        if logs.isEmpty {
          ContentUnavailableView(
            "No sessions",
            systemImage: "list.bullet.rectangle",
            description: Text("No sessions were logged with \(planName).")
          )
        } else {
          List {
            Section {
              ForEach(logs, id: \.id) { log in
                NavigationLink {
                  SessionLogDetailView(log: log)
                } label: {
                  LogRow(log: log)
                }
              }
            } header: {
              Text("\(planName) · oldest to newest")
            }
          }
        }
      }
      .navigationTitle(planName)
      .navigationBarTitleDisplayMode(.inline)
    }
  }
#endif
