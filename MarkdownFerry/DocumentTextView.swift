import FerryKit
import SwiftUI

/// The document body: rendered markdown, a heading list, and the reader's place.
struct DocumentTextView: View {
    var markdown: String
    var theme: DocumentTheme = .standard
    var chrome: ReadingChrome = .system
    /// Empty until a later step supplies a selection action such as clip to agent.
    var selectionActions: [SelectionMenuAction] = []

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @State private var rendered: RenderedMarkdown
    @State private var showingOutline = false
    @State private var jumpAnchor: HeadingAnchor?
    @State private var jumpGeneration = 0

    init(
        markdown: String,
        theme: DocumentTheme = .standard,
        chrome: ReadingChrome = .system,
        selectionActions: [SelectionMenuAction] = []
    ) {
        self.markdown = markdown
        self.theme = theme
        self.chrome = chrome
        self.selectionActions = selectionActions
        _rendered = State(initialValue: RenderedMarkdown(markdown: markdown, theme: theme))
    }

    var body: some View {
        ReadOnlyDocumentText(
            markdown: markdown,
            rendered: rendered,
            theme: theme,
            chrome: chrome,
            dynamicTypeSize: dynamicTypeSize,
            jumpAnchor: jumpAnchor,
            jumpGeneration: jumpGeneration,
            selectionActions: selectionActions
        )
        .background(DocumentTextDrawing.color(theme.background))
        .ignoresSafeArea(edges: .vertical)
        .scrollEdgeEffectStyle(.automatic, for: .vertical)
        .toolbar {
            if !rendered.outline.isEmpty {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showingOutline = true
                    } label: {
                        Image(systemName: "list.bullet")
                    }
                    .accessibilityLabel("Headings")
                    .popover(isPresented: Binding(
                        get: { showingOutline && scenePhase == .active },
                        set: { showingOutline = $0 }
                    )) {
                        outlineList
                    }
                }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                showingOutline = false
            }
        }
        .onChange(of: markdown) { _, newValue in
            rendered = RenderedMarkdown(markdown: newValue, theme: theme)
        }
        .onChange(of: theme) { _, newValue in
            rendered = RenderedMarkdown(markdown: markdown, theme: newValue)
        }
        .onChange(of: rendered.outline.isEmpty) { _, isEmpty in
            if isEmpty {
                showingOutline = false
            }
        }
    }

    private var outlineList: some View {
        NavigationStack {
            List(rendered.outline) { heading in
                Button {
                    jumpAnchor = heading.anchor
                    jumpGeneration += 1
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
