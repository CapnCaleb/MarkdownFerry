import Foundation

/// What became of one diagram.
nonisolated enum DiagramOutcome: Sendable {
    case drawn(DiagramDrawing)
    case failed
}

/// The diagrams of one open document, in memory only.
///
/// Each source is drawn once for each set of colors. A scroll, a rotation, or a text-size change uses the
/// drawing already here. The web view exists only while something is waiting to be drawn.
@MainActor
final class DiagramStore {
    /// Runs after a drawing finishes or fails.
    var onFinish: (() -> Void)?
    private(set) var renderCount = 0

    private var wanted: Set<DiagramRequest> = []
    private var outcomes: [DiagramRequest: DiagramOutcome] = [:]
    private var waiting: [DiagramRequest] = []
    private var worker: Task<Void, Never>?

    deinit {
        worker?.cancel()
    }

    func outcome(for request: DiagramRequest) -> DiagramOutcome? {
        outcomes[request]
    }

    /// Replaces what the document shows. Drawings it no longer uses are dropped.
    func show(_ requests: [DiagramRequest]) {
        wanted = Set(requests)
        outcomes = outcomes.filter { wanted.contains($0.key) }
        var queued: Set<DiagramRequest> = []
        waiting = requests.filter { outcomes[$0] == nil && queued.insert($0).inserted }
        guard worker == nil, !waiting.isEmpty else { return }
        worker = Task { [weak self] in
            var renderer: MermaidRenderer?
            while !Task.isCancelled, let request = self?.takeNext() {
                if renderer?.isSpent != false {
                    renderer = try? await MermaidRenderer.open()
                }
                let drawing = try? await renderer?.render(request)
                self?.finish(request, drawing.map(DiagramOutcome.drawn) ?? .failed)
            }
        }
    }

    /// The next request with no outcome. Nil ends the worker, which releases the web view.
    private func takeNext() -> DiagramRequest? {
        while !waiting.isEmpty {
            let request = waiting.removeFirst()
            if outcomes[request] == nil { return request }
        }
        worker = nil
        return nil
    }

    private func finish(_ request: DiagramRequest, _ outcome: DiagramOutcome) {
        renderCount += 1
        guard wanted.contains(request) else { return }
        outcomes[request] = outcome
        onFinish?()
    }
}
