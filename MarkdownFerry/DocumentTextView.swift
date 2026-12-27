import SwiftUI

/// Read-only document text. Step 6 replaces this view with the markdown renderer.
///
/// The window owns the text and the reload control. This view only draws the string.
struct DocumentTextView: View {
    var text: String

    var body: some View {
        ScrollView {
            Text(text)
                .font(.body)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(ViewerLayout.padding)
        }
    }
}
