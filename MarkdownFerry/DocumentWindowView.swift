import SwiftUI

/// One document in its own window. The text stays in the model for this process only.
struct DocumentWindowView: View {
    var session: ViewerSession
    var windowID: DocumentWindowID?

    @State private var model: DocumentWindowModel?

    var body: some View {
        NavigationStack {
            Group {
                if let model {
                    DocumentWindowContent(model: model)
                } else {
                    ProgressView("Opening")
                }
            }
        }
        .onAppear {
            adopt(windowID)
        }
        .onChange(of: windowID) { _, newID in
            adopt(newID)
        }
    }

    private func adopt(_ id: DocumentWindowID?) {
        if let model, model.phase != .gone || id == nil {
            model.loadIfNeeded()
            return
        }
        let next = session.makeDocumentWindow(id)
        model = next
        next.loadIfNeeded()
    }
}

private struct DocumentWindowContent: View {
    @Bindable var model: DocumentWindowModel

    var body: some View {
        Group {
            switch model.phase {
            case .loading:
                ProgressView("Opening")
            case .gone:
                ContentUnavailableView(
                    "This document is gone",
                    systemImage: "doc.text",
                    description: Text("Open it again from your Mac.")
                )
                .accessibilityLabel("This document is gone. Open it again from your Mac.")
            case .failed:
                ContentUnavailableView {
                    Label("Couldn't Open", systemImage: "doc.text")
                } description: {
                    Text(model.failureMessage)
                } actions: {
                    Button("Try Again") {
                        model.retryLoad()
                    }
                }
            case .ready:
                DocumentTextView(markdown: model.text ?? "")
                    .safeAreaBar(edge: .top, spacing: 0) {
                        if model.removed || model.reloadFailed {
                            statusCapsule
                        }
                    }
            }
        }
        .navigationTitle(model.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await model.reload() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .accessibilityLabel("Reload")
                .accessibilityHidden(!model.updateAvailable || model.removed)
                .disabled(!model.updateAvailable || model.removed)
                .opacity(model.updateAvailable && !model.removed ? 1 : 0)
            }
        }
    }

    private var statusCapsule: some View {
        Text(model.removed ? "Removed from your Mac" : "Couldn't reload")
            .font(.caption)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.thinMaterial, in: Capsule())
            .padding(.top, ViewerLayout.reloadInset)
            .accessibilityAddTraits(.isStaticText)
    }
}
