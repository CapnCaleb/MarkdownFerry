import SwiftUI
import FerryKit

/// The six-digit code shown on the Mac.
struct PasscodeEntryView: View {
    @Bindable var model: MacLibraryModel
    var onPaired: () -> Void

    @FocusState private var focused: Bool

    var body: some View {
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
                .onChange(of: model.passcodeDigits) { _, newValue in
                    let digits = String(newValue.filter { $0.isASCII && $0.isNumber }.prefix(PairingPasscode.digitCount))
                    if digits != newValue {
                        model.passcodeDigits = digits
                    }
                }
            Button("Pair") {
                submit()
            }
            .buttonStyle(.borderedProminent)
            .disabled(model.passcodeDigits.count != PairingPasscode.digitCount || model.phase == .connecting)
        }
        .padding(ViewerLayout.padding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { focused = true }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Pair") {
                    submit()
                }
                .disabled(model.passcodeDigits.count != PairingPasscode.digitCount)
            }
        }
    }

    private var prompt: String {
        switch model.passcodePrompt {
        case .storedKeyRejected:
            "This Mac needs the code shown on its screen."
        case .wrongCode:
            "That code didn't work. Enter the code shown on \(model.macName)."
        case .firstTime, .none:
            "Enter the code shown on \(model.macName)."
        }
    }

    private func submit() {
        focused = false
        Task {
            await model.submitPasscode()
            onPaired()
        }
    }
}
