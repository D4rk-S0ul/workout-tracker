import Foundation

#if canImport(SwiftUI)
  import SwiftUI

  /// A text field backed by local draft text. Every edit stays local until the
  /// user submits, moves focus away, or leaves the field (toggling Edit -> Done),
  /// so names containing spaces can be typed normally and the plan is saved once.
  struct EditableNameField: View {
    let placeholder: String
    let value: String
    let onCommit: (String) -> Void

    @State private var text: String
    @FocusState private var focused: Bool

    init(_ placeholder: String, value: String, onCommit: @escaping (String) -> Void) {
      self.placeholder = placeholder
      self.value = value
      self.onCommit = onCommit
      _text = State(initialValue: value)
    }

    var body: some View {
      TextField(placeholder, text: $text)
        .focused($focused)
        .submitLabel(.done)
        .onSubmit { commit() }
        .onChange(of: focused) { _, isFocused in
          if !isFocused { commit() }
        }
        .onChange(of: value) { _, newValue in
          if !focused && newValue != text {
            text = newValue
          }
        }
        .onDisappear { commit() }
    }

    private func commit() {
      let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
      if trimmed.isEmpty {
        text = value
        return
      }
      text = trimmed
      if trimmed != value {
        onCommit(trimmed)
      }
    }
  }
#endif
