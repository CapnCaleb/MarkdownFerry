import FerryKit
import SwiftUI

/// One document, in its own window or filling the scene. The text stays in the model.
///
/// `onDismiss` is set when the document fills the scene. A window leaves it nil and
/// closes with the system control.
struct DocumentWindowView: View {
    var session: ViewerSession
    var windowID: DocumentWindowID?
    var onDismiss: (() -> Void)? = nil

    @Environment(\.scenePhase) private var scenePhase
    @State private var model: DocumentWindowModel?

    var body: some View {
        ZStack {
            NavigationStack {
                Group {
                    if let model {
                        DocumentWindowContent(model: model)
                    } else {
                        ProgressView("Opening")
                    }
                }
                .containerBackground(pageColor, for: .navigation)
                .preferredColorScheme(readingColorScheme(readingTheme.chrome))
                .toolbarColorScheme(readingColorScheme(readingTheme.chrome), for: .navigationBar)
                .toolbar {
                    if let onDismiss {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(action: onDismiss) {
                                Image(systemName: "xmark")
                            }
                            .accessibilityLabel("Done")
                        }
                    }
                }
            }
            .accessibilityHidden(scenePhase != .active)
            if scenePhase != .active {
                pageColor
                    .ignoresSafeArea()
                    .accessibilityHidden(true)
            }
        }
        .onAppear {
            adopt(windowID)
        }
        .onChange(of: windowID) { _, newID in
            adopt(newID)
        }
        .task(id: windowID) {
            adopt(windowID)
            model?.useSavedThemeIfUnchosen()
        }
    }

    private var readingTheme: ReadingTheme {
        model?.themeID ?? ReadingThemePreference.standard.identifier
    }

    private var pageColor: Color {
        DocumentTextDrawing.color(readingTheme.documentTheme.background)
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
    @Environment(\.scenePhase) private var scenePhase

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
                DocumentTextView(
                    markdown: model.text ?? "",
                    theme: model.theme,
                    chrome: model.themeID.chrome
                )
                    .safeAreaBar(edge: .top, spacing: 0) {
                        if model.removed || model.reloadFailed {
                            statusCapsule
                        }
                    }
            }
        }
        .navigationTitle(scenePhase == .active ? model.title : "")
        .navigationBarTitleDisplayMode(.inline)
        .containerBackground(DocumentTextDrawing.color(model.theme.background), for: .navigation)
        .preferredColorScheme(readingColorScheme(model.themeID.chrome))
        .toolbarColorScheme(readingColorScheme(model.themeID.chrome), for: .navigationBar)
        .background(DocumentTextDrawing.color(model.theme.background).ignoresSafeArea())
        .toolbar {
            if model.phase == .ready {
                ToolbarItem(placement: .topBarTrailing) {
                    themeMenu
                }
                .visibilityPriority(ReaderToolbarPriority.theme)
            }
            if model.updateAvailable && !model.removed {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await model.reload() }
                    } label: {
                        Label("Reload", systemImage: "arrow.clockwise")
                    }
                    .accessibilityLabel("Reload")
                }
                .visibilityPriority(ReaderToolbarPriority.reload)
            }
        }
    }

    private var themeMenu: some View {
        Menu {
            Picker("Theme", selection: Binding(
                get: { model.themeID },
                set: { model.selectTheme($0) }
            )) {
                ForEach(ReadingTheme.allCases) { theme in
                    Text(theme.title).tag(theme)
                }
            }
            .pickerStyle(.inline)
        } label: {
            Label("Theme", systemImage: "circle.lefthalf.filled")
        }
        .accessibilityLabel("Theme")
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

/// Which trailing reader control stays on screen the longest.
///
/// A lower priority moves into the overflow menu first. Headings stay the longest.
/// Reload is above the theme because it is the way to pick up an edit. The theme
/// and scroll-to-top give up their slots before either of those.
enum ReaderToolbarPriority {
    static let headings = ToolbarItemVisibilityPriority.high
    static let reload = ToolbarItemVisibilityPriority(lowerThan: headings)
    static let theme = ToolbarItemVisibilityPriority(lowerThan: reload)
    static let scrollToTop = ToolbarItemVisibilityPriority(lowerThan: theme)
}

private func readingColorScheme(_ chrome: ReadingChrome) -> ColorScheme? {
    switch chrome {
    case .system:
        nil
    case .light:
        .light
    case .dark:
        .dark
    }
}
