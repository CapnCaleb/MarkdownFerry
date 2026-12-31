import FerryKit
import SwiftUI

/// The document body: rendered markdown, a heading list, and the reader's place.
struct DocumentTextView: View {
    var markdown: String
    var theme: DocumentTheme = .standard
    var chrome: ReadingChrome = .system
    /// What the reader adds to the selection menu.
    var selectionActions: [SelectionMenuAction] = []

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @State private var renderCache = MarkdownRenderCache()
    @State private var diagrams = DiagramStore()
    @State private var openedDiagram: OpenedDiagram?
    @State private var openedTable: OpenedTable?
    @State private var showingOutline = false
    @State private var queuedAnchor: HeadingAnchor?
    @State private var jumpAnchor: HeadingAnchor?
    @State private var jumpGeneration = 0
    /// Bumped for every jump so a heading scheduled as the list closes cannot overwrite a later one.
    @State private var jumpTicket = 0

    var body: some View {
        let rendered = renderCache.content(markdown: markdown, theme: theme)
        GeometryReader { proxy in
            ReadOnlyDocumentText(
                markdown: markdown,
                rendered: rendered,
                theme: theme,
                chrome: chrome,
                dynamicTypeSize: dynamicTypeSize,
                verticalSafeArea: proxy.safeAreaInsets,
                jumpAnchor: jumpAnchor,
                jumpGeneration: jumpGeneration,
                selectionActions: selectionActions,
                diagrams: diagrams,
                onOpenDiagram: { openedDiagram = $0 },
                onOpenTable: { openedTable = OpenedTable(table: $0) }
            )
            .ignoresSafeArea(edges: .vertical)
            .scrollEdgeEffectStyle(.automatic, for: .vertical)
        }
        .background(DocumentTextDrawing.color(theme.background))
        .scrollEdgeEffectStyle(.automatic, for: .vertical)
        .toolbar {
            if !rendered.outline.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingOutline = true
                    } label: {
                        Label("Headings", systemImage: "list.bullet")
                    }
                    .accessibilityLabel("Headings")
                    .popover(isPresented: Binding(
                        get: { showingOutline && scenePhase == .active },
                        set: { showingOutline = $0 }
                    )) {
                        outlineList(rendered.outline)
                    }
                }
                .visibilityPriority(ReaderToolbarPriority.headings)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    jumpToTop()
                } label: {
                    Label("Scroll to Top", systemImage: "arrow.up.to.line")
                }
                .accessibilityLabel("Scroll to Top")
            }
            .visibilityPriority(ReaderToolbarPriority.scrollToTop)
        }
        .fullScreenCover(item: $openedDiagram) { diagram in
            DiagramZoomView(diagram: diagram)
        }
        .fullScreenCover(item: $openedTable) { table in
            TableZoomView(opened: table, theme: theme, chrome: chrome, selectionActions: selectionActions)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                showingOutline = false
            }
        }
        .onChange(of: showingOutline) { _, showing in
            guard !showing, let anchor = queuedAnchor else { return }
            queuedAnchor = nil
            // After this turn, so the jump is not in the same transaction as the list closing.
            scheduleJump(to: anchor)
        }
        .onChange(of: rendered.outline.isEmpty) { _, isEmpty in
            if isEmpty {
                showingOutline = false
            }
        }
        #if DEBUG
        .task {
            guard let title = DebugLaunchFixture.headingTitle,
                  let heading = rendered.outline.first(where: { $0.title == title }) else { return }
            scheduleJump(to: heading.anchor)
        }
        #endif
    }

    private func jumpToTop() {
        queuedAnchor = nil
        showingOutline = false
        scheduleJump(to: nil)
    }

    private func scheduleJump(to anchor: HeadingAnchor?) {
        jumpTicket += 1
        let ticket = jumpTicket
        Task { @MainActor in
            guard ticket == jumpTicket else { return }
            jumpAnchor = anchor
            jumpGeneration += 1
        }
    }

    private func outlineList(_ outline: [MarkdownHeading]) -> some View {
        NavigationStack {
            List(outline) { heading in
                Button {
                    queuedAnchor = heading.anchor
                    showingOutline = false
                } label: {
                    Text(heading.title)
                        .multilineTextAlignment(.leading)
                        .padding(.leading, ViewerLayout.outlineIndent * CGFloat(max(heading.level - 1, 0)))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
            }
            .navigationTitle("Headings")
            .navigationBarTitleDisplayMode(.inline)
        }
        .frame(minWidth: ViewerLayout.outlineWidth, minHeight: ViewerLayout.outlineHeight)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

/// The rendered document for the current markdown and theme.
///
/// Held by the view so a body pass does not parse again, and updated from those
/// inputs on every pass so the first paint cannot keep an earlier theme.
@MainActor
private final class MarkdownRenderCache {
    private var markdown: String?
    private var theme: DocumentTheme?
    private var rendered = RenderedMarkdown(markdown: "", theme: .standard)

    func content(markdown: String, theme: DocumentTheme) -> RenderedMarkdown {
        if self.markdown != markdown || self.theme != theme {
            self.markdown = markdown
            self.theme = theme
            rendered = RenderedMarkdown(markdown: markdown, theme: theme)
        }
        return rendered
    }
}
