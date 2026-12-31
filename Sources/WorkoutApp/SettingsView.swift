import Foundation

#if canImport(SwiftUI)
  import SwiftUI

  struct SettingsView: View {
    @ObservedObject var model: AppShellModel

    private var globalAdjustmentBinding: Binding<Bool> {
      Binding(
        get: { model.settings.isEnabledGlobally },
        set: { model.setGlobalAdjustmentEnabled($0) }
      )
    }

    private var reductionBinding: Binding<Double> {
      Binding(
        get: { model.settings.reductionPercentagePoints },
        set: { model.setReductionPercentagePoints($0) }
      )
    }

    var body: some View {
      List {
        Section {
          Toggle("Enable globally", isOn: globalAdjustmentBinding)
          HStack {
            Text("Reduction")
            Spacer()
            Text(ShellFormatting.percentText(model.settings.reductionPercentagePoints))
              .foregroundStyle(.secondary)
              .monospacedDigit()
            Stepper(
              "Reduction percentage",
              value: reductionBinding,
              in: 0.5...50,
              step: 0.5
            )
            .labelsHidden()
          }
        } header: {
          Text("Adjustment Rule")
        } footer: {
          Text(
            "Applies only to plans where adjustment is also turned on. After a missed training day, target weights drop by this percentage."
          )
        }

        Section {
          HStack {
            Text("Storage")
            Spacer()
            Text("On This Device")
              .foregroundStyle(.secondary)
          }
        } header: {
          Text("Data")
        } footer: {
          Text("Plans, logs and settings stay on this device. No account, cloud sync or push.")
        }
      }
      .navigationTitle("Settings")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar(.hidden, for: .tabBar)
    }
  }
#endif
