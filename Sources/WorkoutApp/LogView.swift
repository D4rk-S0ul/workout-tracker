import Foundation

#if canImport(SwiftUI)
  import SwiftUI
  import WorkoutCore

  struct LogExerciseTable: Identifiable {
    let lift: String
    let rows: [LogTableRow]
    var id: String { lift }
    var maxSets: Int { rows.map(\.sets.count).max() ?? 0 }
  }

  struct LogTableRow: Identifiable {
    let log: SessionLog
    let sets: [SetLog]
    var id: UUID { log.id }
  }

  struct LogView: View {
    @ObservedObject var model: AppShellModel
    @State private var selectedLift = ""

    private var tables: [LogExerciseTable] {
      var order: [String] = []
      var rowsByLift: [String: [LogTableRow]] = [:]
      for log in model.activeLogs {
        for exercise in log.exercises {
          if rowsByLift[exercise.lift] == nil {
            order.append(exercise.lift)
          }
          rowsByLift[exercise.lift, default: []].append(
            LogTableRow(log: log, sets: exercise.sets)
          )
        }
      }
      return order.map { lift in
        LogExerciseTable(lift: lift, rows: rowsByLift[lift] ?? [])
      }
    }

    private var liftSelection: Binding<String> {
      Binding(
        get: {
          tables.contains { $0.id == selectedLift } ? selectedLift : (tables.first?.id ?? "")
        },
        set: { selectedLift = $0 }
      )
    }

    private var selectedTable: LogExerciseTable? {
      tables.first { $0.id == liftSelection.wrappedValue }
    }

    var body: some View {
      NavigationStack {
        Group {
          if model.activePlan == nil {
            ContentUnavailableView(
              "No active plan",
              systemImage: "list.bullet",
              description: Text("Activate a plan in Plan to see its sessions here.")
            )
          } else if model.activeLogs.isEmpty {
            ContentUnavailableView(
              "No sessions yet",
              systemImage: "tablecells",
              description: Text("Start a session from Today and its per-exercise table appears here.")
            )
          } else {
            List {
              Section {
                Picker("Exercise", selection: liftSelection) {
                  ForEach(tables) { table in
                    Text(table.lift).tag(table.id)
                  }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
              } header: {
                HStack {
                  Text("Current Plan · per exercise")
                  Spacer()
                  Text(ShellFormatting.sessionCountText(model.activeLogs.count))
                }
              }

              if let table = selectedTable {
                Section(table.lift) {
                  ExerciseLogTableView(table: table)
                    .padding(.vertical, 4)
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

  private struct ExerciseLogTableView: View {
    let table: LogExerciseTable

    var body: some View {
      VStack(alignment: .leading, spacing: 8) {
        Text(table.lift)
          .font(.headline)
        ScrollView(.horizontal, showsIndicators: false) {
          Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 8) {
            GridRow {
              Text("Date")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
              ForEach(0..<table.maxSets, id: \.self) { index in
                Text("Set \(index + 1)")
                  .font(.caption.weight(.semibold))
                  .foregroundStyle(.secondary)
              }
            }
            GridRow {
              Divider()
                .gridCellColumns(table.maxSets + 1)
            }
            ForEach(table.rows) { row in
              GridRow {
                VStack(alignment: .leading, spacing: 1) {
                  Text(ShellFormatting.logDate(row.log.startedAt))
                    .font(.subheadline.weight(.medium))
                  Text("W\(row.log.weekNumber) · \(row.log.dayName)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }
                ForEach(0..<table.maxSets, id: \.self) { index in
                  if row.sets.indices.contains(index) {
                    Text(ShellFormatting.setLogCell(row.sets[index]))
                      .font(.subheadline.monospacedDigit())
                  } else {
                    Text("—")
                      .font(.subheadline)
                      .foregroundStyle(.tertiary)
                  }
                }
              }
            }
          }
          .padding(.vertical, 2)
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
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 6) {
              GridRow {
                Text("Set").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text("Weight").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text("Reps").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
              }
              ForEach(Array(exercise.sets.enumerated()), id: \.offset) { setIndex, set in
                GridRow {
                  Text("\(setIndex + 1)").font(.subheadline)
                  Text("\(ShellFormatting.numberText(set.targetKg)) kg")
                    .font(.subheadline.monospacedDigit())
                  Text("\(set.targetReps)")
                    .font(.subheadline.monospacedDigit())
                }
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
            systemImage: "list.bullet",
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
