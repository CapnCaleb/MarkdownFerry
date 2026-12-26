import SwiftUI

struct ContentView: View {
    var body: some View {
        ContentUnavailableView("No Document", systemImage: "doc.text")
    }
}

#Preview {
    ContentView()
}
