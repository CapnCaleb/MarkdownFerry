import FerryKit
import SwiftUI

/// The review of one document: clips and notes in order, and the control that sends or shares them.
struct ReviewView: View {
    var model: ReviewModel
    var document: ReviewedDocument

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @FocusState private var focusedNote: ReviewItem.ID?
    @State private var confirmingDiscard = false

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Review")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { toolbar }
        }
        // The quotes are document text, so the app switcher does not see them either.
        .overlay {
            if scenePhase != .active {
                Color(uiColor: .systemBackground)
                    .ignoresSafeArea()
                    .accessibilityHidden(true)
            }
        }
        .accessibilityHidden(scenePhase != .active)
        .presentationDetents([.medium, .large])
        .sensoryFeedback(trigger: model.delivery) { _, delivery in
            switch delivery {
            case .sent: .success
            case .failed: .error
            case .idle, .sending: nil
            }
        }
        .onDisappear {
            model.finishEditing()
        }
    }

    @ViewBuilder
    private var content: some View {
        if model.items.isEmpty {
            if model.delivery == .sent {
                ContentUnavailableView(
                    "Review Sent",
                    systemImage: "checkmark.circle",
                    description: Text("\(model.macName ?? "Your Mac") saved it.")
                )
            } else {
                ContentUnavailableView(
                    "Nothing to Review Yet",
                    systemImage: ReviewSymbol.review,
                    description: Text("Select text in the document and tap Clip, or add a note.")
                )
            }
        } else {
            list
        }
    }

    private var list: some View {
        List {
            deliveryStatus
            ForEach(model.items) { item in
                ReviewItemRow(
                    item: item,
                    note: Binding(
                        get: { model.note(for: item.id) },
                        set: { model.setNote($0, for: item.id) }
                    ),
                    focusedNote: $focusedNote
                )
            }
            .onDelete { model.remove(atOffsets: $0) }
            .onMove { model.move(fromOffsets: $0, toOffset: $1) }
        }
        .scrollDismissesKeyboard(.interactively)
        .disabled(model.isSending)
    }

    @ViewBuilder
    private var deliveryStatus: some View {
        switch model.delivery {
        case .idle:
            EmptyView()
        case .sending:
            HStack(spacing: ViewerLayout.rowSpacing) {
                ProgressView()
                Text("Sending to \(model.macName ?? "your Mac")")
            }
            .foregroundStyle(.secondary)
        case .sent:
            Label("Sent. What you added since is below.", systemImage: "checkmark.circle")
                .foregroundStyle(.secondary)
        case .failed(let message):
            Label("\(message) Your review is still here.", systemImage: "exclamationmark.triangle")
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button(role: .close) {
                dismiss()
            }
        }
        // Return starts a new line in a note, so typing needs its own way out. It takes the place of everything
        // but Close, so nothing floats over the keyboard.
        if focusedNote != nil {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") {
                    focusedNote = nil
                }
            }
        } else {
            reviewActions
        }
    }

    /// The controls for the whole review, while no note is being typed.
    @ToolbarContentBuilder
    private var reviewActions: some ToolbarContent {
        if !model.items.isEmpty {
            ToolbarItem(placement: .topBarTrailing) {
                EditButton()
                    .disabled(model.isSending)
            }
        }
        if model.macName == nil || !model.items.isEmpty {
            ToolbarItem(placement: .confirmationAction) {
                deliver
            }
        }
        ToolbarItem(placement: .bottomBar) {
            Button {
                focusedNote = model.addNote()
            } label: {
                Label("Add Note", systemImage: "square.and.pencil")
                    .labelStyle(.titleAndIcon)
            }
            .disabled(model.isSending)
        }
        ToolbarSpacer(.flexible, placement: .bottomBar)
        ToolbarItem(placement: .bottomBar) {
            Button(role: .destructive) {
                confirmingDiscard = true
            } label: {
                Label("Discard Review", systemImage: "trash")
            }
            .disabled(model.items.isEmpty || model.isSending)
            .confirmationDialog("Discard this review?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                Button("Discard Review", role: .destructive) {
                    model.discard()
                }
            } message: {
                Text("Its clips and notes are not saved anywhere else.")
            }
        }
    }

    /// Back to the Mac the document came from, or the share sheet when there is no such Mac.
    @ViewBuilder
    private var deliver: some View {
        let review = model.review(of: document)
        if model.macName != nil {
            Button {
                focusedNote = nil
                model.send(document)
            } label: {
                Label("Send", systemImage: "paperplane")
            }
            .disabled(review == nil || model.isSending)
        } else if let review {
            let shared = SharedReview(review: review)
            ShareLink(item: shared, preview: SharePreview(shared.fileName))
        } else {
            Button("Share", systemImage: "square.and.arrow.up") {}
                .disabled(true)
        }
    }
}

enum ReviewSymbol {
    static let review = "text.bubble"
    static let clip = "text.quote"
}

/// One clip with its note, or a note on its own.
private struct ReviewItemRow: View {
    var item: ReviewItem
    @Binding var note: String
    var focusedNote: FocusState<ReviewItem.ID?>.Binding

    var body: some View {
        VStack(alignment: .leading, spacing: ViewerLayout.rowSpacing) {
            ForEach(Array(item.quotes.enumerated()), id: \.offset) { _, quote in
                ReviewQuoteView(quote: quote)
            }
            TextField(item.quotes.isEmpty ? "Note" : "Add a note", text: $note, axis: .vertical)
                .focused(focusedNote, equals: item.id)
        }
        .padding(.vertical, ViewerLayout.captionSpacing)
    }
}

private struct ReviewQuoteView: View {
    var quote: ReviewQuote

    var body: some View {
        HStack(spacing: ViewerLayout.rowSpacing) {
            Capsule()
                .fill(.tertiary)
                .frame(width: ViewerLayout.quoteBarWidth)
            VStack(alignment: .leading, spacing: ViewerLayout.captionSpacing) {
                if case .code(_, let language?) = quote {
                    Text(language)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(quote.text)
                    .font(isCode ? .callout.monospaced() : .callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(ViewerLayout.quoteLineLimit)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Quote: \(quote.text)")
    }

    private var isCode: Bool {
        if case .code = quote { return true }
        return false
    }
}
