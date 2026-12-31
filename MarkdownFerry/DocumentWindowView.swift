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
    @State private var confirmingClose = false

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
                            Button {
                                if model?.review.items.isEmpty == false {
                                    confirmingClose = true
                                } else {
                                    onDismiss()
                                }
                            } label: {
                                Image(systemName: "xmark")
                            }
                            .accessibilityLabel("Done")
                            .confirmationDialog(
                                "Discard this review?",
                                isPresented: $confirmingClose,
                                titleVisibility: .visible
                            ) {
                                Button("Discard and Close", role: .destructive, action: onDismiss)
                            } message: {
                                Text("Closing the document loses the clips and notes you have not sent.")
                            }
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
    @State private var showingReview = false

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
                    chrome: model.themeID.chrome,
                    selectionActions: [
                        SelectionMenuAction(title: "Clip", systemImage: ReviewSymbol.clip) { [weak model] quotes in
                            model?.clip(quotes)
                        },
                    ]
                )
                    .clipConfirmation(trigger: model.review.clipCount)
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
        .sheet(isPresented: $showingReview) {
            if let document = model.reviewed {
                ReviewView(model: model.review, document: document)
            }
        }
        .sensoryFeedback(.success, trigger: model.review.clipCount)
        .onChange(of: model.review.clipCount) {
            AccessibilityNotification.Announcement("Clipped").post()
        }
        .toolbar {
            if model.phase == .ready {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingReview = true
                    } label: {
                        Label("Review", systemImage: ReviewSymbol.review)
                    }
                    .badge(model.review.items.count)
                    .accessibilityLabel("Review")
                    .accessibilityValue("\(model.review.items.count) items")
                }
                .visibilityPriority(ReaderToolbarPriority.review)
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
        StatusCapsule(content: Text(model.removed ? "Removed from your Mac" : "Couldn't reload"))
            .padding(.top, ViewerLayout.reloadInset)
            .accessibilityAddTraits(.isStaticText)
    }
}

/// A short status over the page.
private struct StatusCapsule<Content: View>: View {
    var content: Content

    var body: some View {
        content
            .font(.caption)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.thinMaterial, in: Capsule())
    }
}

extension View {
    /// Says "Clipped" at the bottom for a moment each time `trigger` changes.
    func clipConfirmation(trigger: Int) -> some View {
        modifier(ClipConfirmation(trigger: trigger))
    }
}

private struct ClipConfirmation: ViewModifier {
    var trigger: Int

    @State private var isShowing = false

    private static let duration: Duration = .seconds(1.5)

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if isShowing {
                    StatusCapsule(content: Label("Clipped", systemImage: "checkmark"))
                        .padding(.bottom, ViewerLayout.padding)
                        .transition(.opacity)
                }
            }
            .onChange(of: trigger) {
                withAnimation { isShowing = true }
            }
            // One sleep for each clip, and none otherwise.
            .task(id: trigger) {
                guard isShowing, (try? await Task.sleep(for: Self.duration)) != nil else { return }
                withAnimation { isShowing = false }
            }
    }
}

/// Which trailing reader control stays on screen the longest.
///
/// A lower priority moves into the overflow menu first. Review stays the longest, because its badge is
/// the count of what has been clipped, and headings are next.
/// Reload is above the theme because it is the way to pick up an edit. The theme
/// and scroll-to-top give up their slots before either of those.
enum ReaderToolbarPriority {
    static let review = ToolbarItemVisibilityPriority.high
    static let headings = ToolbarItemVisibilityPriority(lowerThan: review)
    static let reload = ToolbarItemVisibilityPriority(lowerThan: headings)
    static let theme = ToolbarItemVisibilityPriority(lowerThan: reload)
    static let scrollToTop = ToolbarItemVisibilityPriority(lowerThan: theme)
}

func readingColorScheme(_ chrome: ReadingChrome) -> ColorScheme? {
    switch chrome {
    case .system:
        nil
    case .light:
        .light
    case .dark:
        .dark
    }
}
