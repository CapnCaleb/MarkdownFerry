import SwiftUI
import UIKit
import FerryKit

/// The six-digit code shown on the Mac. Pair is in the navigation bar and nowhere else.
struct PasscodeEntryView: View {
    @Bindable var model: MacLibraryModel
    var onPaired: () -> Void

    @FocusState private var focused: Bool

    var body: some View {
        // Landscape leaves little room above the keyboard, and large text needs more, so this scrolls when it must.
        ScrollView {
            VStack(spacing: ViewerLayout.padding) {
                Text(prompt)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                TextField("Code", text: $model.passcodeDigits)
                    .keyboardType(.numberPad)
                    .textContentType(.none)
                    .multilineTextAlignment(.center)
                    .font(.title.monospacedDigit())
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: ViewerLayout.passcodeWidth)
                    .focused($focused)
                    .submitLabel(.go)
                    .onSubmit(submit)
                    .onChange(of: model.passcodeDigits) { _, newValue in
                        let digits = String(newValue.filter { $0.isASCII && $0.isNumber }.prefix(PairingPasscode.digitCount))
                        if digits != newValue {
                            model.passcodeDigits = digits
                        }
                    }
            }
            .padding(ViewerLayout.padding)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .scrollBounceBehavior(.basedOnSize)
        .onAppear { focused = true }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Pair", action: submit)
                    .disabled(!model.passcodeIsComplete)
            }
        }
    }

    private var prompt: String {
        if model.noLongerRecognized {
            return "\(model.macName) doesn't recognize this \(UIDevice.current.localizedModel) anymore. Pair again with the code shown on it."
        }
        if model.passcodePrompt == .wrongCode {
            return "That code didn't work. Enter the code shown on \(model.macName)."
        }
        return "Enter the code shown on \(model.macName)."
    }

    /// Return on a hardware keyboard comes here too, so the code is checked again.
    private func submit() {
        guard model.passcodeIsComplete else { return }
        focused = false
        Task {
            await model.submitPasscode()
            onPaired()
        }
    }
}
