import SwiftUI

struct ServerPlaceholderView: View {
    var body: some View {
        ContentUnavailableView("No Documents", systemImage: "doc.text")
    }
}

#Preview {
    ServerPlaceholderView()
}
