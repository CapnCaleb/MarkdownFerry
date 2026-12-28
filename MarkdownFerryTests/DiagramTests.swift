import FerryKit
import Network
import SwiftUI
import Testing
import UIKit
import WebKit
@testable import MarkdownFerry

private let flowchart = "flowchart TD\n    A[Mac] --> B[iPhone]\n    B --> C[Reader]"

@MainActor
private func request(_ source: String, theme: ReadingTheme = .gridglow) -> DiagramRequest {
    DiagramRequest(source: source, theme: theme.documentTheme, style: .dark)
}

/// Waits for the store to finish, without a poll.
@MainActor
private func finish(_ store: DiagramStore, _ requests: [DiagramRequest]) async {
    let previous = store.onFinish
    await withCheckedContinuation { continuation in
        var waiting: CheckedContinuation<Void, Never>? = continuation
        store.onFinish = {
            previous?()
            guard requests.allSatisfy({ store.outcome(for: $0) != nil }) else { return }
            waiting?.resume()
            waiting = nil
        }
        store.show(requests)
        store.onFinish?()
    }
    store.onFinish = previous
}

@Test
@MainActor
func aDiagramIsDrawnOnceAndABrokenOneFails() async throws {
    let store = DiagramStore()
    let good = request(flowchart)
    let broken = request("flowchart LR\n    A[Unclosed --> B((")
    let empty = request("")
    await finish(store, [good, broken, good, empty])
    guard case .drawn(let drawing)? = store.outcome(for: good) else {
        Issue.record("The flowchart was not drawn")
        return
    }
    #expect(drawing.size.height > drawing.size.width)
    guard case .failed? = store.outcome(for: broken), case .failed? = store.outcome(for: empty) else {
        Issue.record("A source mermaid cannot read must fail")
        return
    }
    #expect(store.renderCount == 3)

    // The same document again, as a text-size change does. Nothing is drawn a second time.
    store.show([good, broken])
    #expect(store.renderCount == 3)
    #expect(store.outcome(for: empty) == nil)

    let image = await drawing.image(size: drawing.size, scale: 1)
    #expect(try hasInk(image))
}

/// ELK is not in the bundled mermaid. A source that asks for it gets the default layout, or the fallback.
@Test
@MainActor
func aDiagramThatAsksForELKStillFinishes() async throws {
    let url = try #require(Bundle.main.url(forResource: "mermaid.min", withExtension: "js"))
    let script = try String(contentsOf: url, encoding: .utf8)
    #expect(!script.localizedCaseInsensitiveContains("org.eclipse.elk"))
    #expect(!script.localizedCaseInsensitiveContains("elkjs"))

    let plain = request(flowchart)
    let elkConfig = "---\nconfig:\n  layout: elk\n---\n"
    let flowcharts = [
        request(elkConfig + flowchart),
        request("%%{init: {'layout': 'elk.stress'}}%%\n" + flowchart),
        request("%%{init: {'flowchart': {'defaultRenderer': 'elk'}}}%%\n" + flowchart),
        request(flowchart.replacing("flowchart TD", with: "flowchart-elk TD")),
    ]
    let stateSource = "stateDiagram-v2\n    [*] --> Paired"
    let state = request(stateSource)
    let elkState = request(elkConfig + stateSource)
    let store = DiagramStore()
    await finish(store, [plain] + flowcharts + [state, elkState])

    guard case .drawn(let expected)? = store.outcome(for: plain) else {
        Issue.record("The flowchart was not drawn")
        return
    }
    for flowchart in flowcharts {
        guard case .drawn(let drawing)? = store.outcome(for: flowchart) else {
            Issue.record("Not drawn: \(flowchart.source)")
            continue
        }
        #expect(drawing.size == expected.size)
    }
    guard case .drawn(let expectedState)? = store.outcome(for: state),
          case .drawn(let drawnState)? = store.outcome(for: elkState) else {
        Issue.record("The state diagram was not drawn")
        return
    }
    #expect(drawnState.size == expectedState.size)
}

/// Mermaid loads each type on first use. All of them must be in the one bundled file, since the page can load nothing.
@Test(arguments: [
    "usecase\n    actor Reader\n    Reader --> \"Open a document\"",
    "agentflow\n    A[Plan] --> B[Act]",
    "flowchart TD\n    subgraph A\n    subgraph B\n    x --> y\n    end\n    end",
    "sequenceDiagram\n    Mac->>Phone: Hello",
    "classDiagram\n    Animal <|-- Dog",
    "erDiagram\n    MAC ||--o{ DOCUMENT : vends",
    "gantt\n    dateFormat YYYY-MM-DD\n    Draw :a1, 2026-01-01, 3d",
    "pie\n    \"A\" : 40\n    \"B\" : 60",
    "gitGraph\n    commit\n    branch next\n    commit",
    "mindmap\n    root((Ferry))\n        Mac\n        Phone",
    "architecture-beta\n    service db(database)[Database]",
    "xychart-beta\n    x-axis [a, b]\n    bar [30, 60]",
])
@MainActor
func aDiagramTypeIsDrawnFromTheBundledFileAlone(source: String) async throws {
    let store = DiagramStore()
    let diagram = request(source)
    await finish(store, [diagram])
    guard case .drawn(let drawing)? = store.outcome(for: diagram) else {
        Issue.record("Not drawn: \(source)")
        return
    }
    #expect(try hasInk(await drawing.image(size: drawing.size, scale: 1)))
}

@Test
@MainActor
func aDiagramStoreReleasesWhileItIsDrawing() async {
    var store: DiagramStore? = DiagramStore()
    weak let released = store
    store?.show([request(flowchart)])
    await Task.yield()
    store = nil
    #expect(released == nil)
}

@Test
@MainActor
func aDiagramPageReleases() async throws {
    var renderer: MermaidRenderer? = try await MermaidRenderer.open()
    weak let page = renderer?.webView
    _ = try await renderer?.render(request(flowchart))
    renderer = nil
    for _ in 0..<50 where page != nil {
        try await Task.sleep(for: .milliseconds(20))
    }
    #expect(page == nil)
}

/// A server on this device is reachable by anything that is allowed to load. The page must not reach it.
@Test
@MainActor
func theDiagramPageCannotReachTheNetwork() async throws {
    let listener = try NWListener(using: .tcp, on: .any)
    let (connections, reached) = AsyncStream.makeStream(of: Void.self)
    listener.newConnectionHandler = { connection in
        reached.yield()
        connection.cancel()
    }
    let port: UInt16 = await withCheckedContinuation { continuation in
        listener.stateUpdateHandler = { [weak listener] state in
            if case .ready = state, let port = listener?.port?.rawValue {
                listener?.stateUpdateHandler = nil
                continuation.resume(returning: port)
            }
        }
        listener.start(queue: .main)
    }
    defer { listener.cancel() }

    let attempt = """
    let fetched = false;
    try { await fetch(url, { mode: 'no-cors' }); fetched = true; } catch {}
    const pictured = await new Promise(done => {
        const image = new Image();
        image.onload = () => done(true);
        image.onerror = () => done(false);
        image.src = url + 'a.png';
    });
    return fetched || pictured;
    """
    let url = "http://127.0.0.1:\(port)/"

    let renderer = try await MermaidRenderer.open()
    #expect(!renderer.webView.configuration.websiteDataStore.isPersistent)
    let loaded = try await renderer.webView.callAsyncJavaScript(attempt, arguments: ["url": url], contentWorld: .page)
    #expect(loaded as? Bool == false)
    // A diagram that names a remote picture has nowhere to go, and neither does a navigation.
    _ = try? await renderer.render(request("flowchart TD\n    A@{ img: \"\(url)b.png\", label: \"x\" } --> B"))
    _ = try await renderer.webView.callAsyncJavaScript(
        "location.href = url", arguments: ["url": url], contentWorld: .page
    )

    // The rules hold alone too, on a page with no policy of its own.
    let rules = try #require(try await WKContentRuleListStore.default().compileContentRuleList(
        forIdentifier: "test-block-everything", encodedContentRuleList: MermaidRenderer.blockEverything
    ))
    let configuration = WKWebViewConfiguration()
    configuration.websiteDataStore = .nonPersistent()
    configuration.userContentController.add(rules)
    let bare = WKWebView(frame: .zero, configuration: configuration)
    let blocked = try await bare.callAsyncJavaScript(attempt, arguments: ["url": url], contentWorld: .page)
    #expect(blocked as? Bool == false)

    try await Task.sleep(for: .milliseconds(300))
    reached.finish()
    var count = 0
    for await _ in connections { count += 1 }
    #expect(count == 0)
}

@Test
@MainActor
func diagramColorsFollowTheThemeAndTheAppearance() {
    let gridglow = DiagramRequest(source: "", theme: .gridglow, style: .light)
    #expect(gridglow.isDark)
    #expect(gridglow.variables["lineColor"] == "#5AF0FF")
    #expect(gridglow.variables["background"] == "#121C34")
    #expect(gridglow == DiagramRequest(source: "", theme: .gridglow, style: .dark))

    let paper = DiagramRequest(source: "", theme: .paper, style: .dark)
    #expect(!paper.isDark)
    #expect(paper.variables["background"] == "#E8E0D2")

    let light = DiagramRequest(source: "", theme: .standard, style: .light)
    let dark = DiagramRequest(source: "", theme: .standard, style: .dark)
    #expect(!light.isDark && dark.isDark)
    #expect(light.variables["primaryTextColor"] == "#000000")
    #expect(dark.variables["primaryTextColor"] == "#FFFFFF")
    // Every color is opaque, so crossing lines do not show through each other.
    #expect(light.variables.values.allSatisfy { $0.count == 7 && $0.hasPrefix("#") })
}

@Test
@MainActor
func aHeadingStaysPutWhenDiagramsAboveItAreDrawn() async throws {
    let filler = Array(repeating: "Filler paragraph.", count: 80).joined(separator: "\n\n")
    let fence = "```mermaid\n\(flowchart)\n```"
    let broken = "```mermaid\nflowchart LR\n A[Unclosed --> B((\n```"
    let markdown = "# Top\n\n\(fence)\n\n\(broken)\n\nText.\n\n## Target\n\n\(filler)"
    let store = DiagramStore()
    let reader = try hostedReader(markdown: markdown, theme: ReadingTheme.gridglow.documentTheme, diagrams: store)
    let textView = reader.textView
    let anchor = try #require(reader.rendered.outline.first { $0.title == "Target" }?.anchor)
    reader.coordinator.noteJump(generation: 1, anchor: anchor)
    reader.coordinator.applyPending(in: textView)
    let before = textView.contentOffset.y
    #expect(abs(try distanceFromTop(of: "Target", in: textView)) <= 1)

    await finish(store, diagramRequests(in: textView))
    textView.layoutIfNeeded()
    #expect(abs(textView.contentOffset.y - before) > 1)
    #expect(abs(try distanceFromTop(of: "Target", in: textView)) <= 1)

    // The broken one is its source under a caption that says so. A clip still has both sources.
    reader.coordinator.noteJump(generation: 2, anchor: nil)
    reader.coordinator.applyPending(in: textView)
    textView.layoutIfNeeded()
    let preview = try #require(firstSubview(of: DiagramPreviewView.self, in: textView))
    #expect(preview.bounds.height > ViewerLayout.diagramPlaceholderHeight)
    let source = try #require(firstSubview(of: CodeBlockContainerView.self, in: textView))
    #expect(source.textView.text.contains("Unclosed"))
    let quoted = DocumentTextDrawing.quotes(
        from: textView.attributedText,
        range: NSRange(location: 0, length: textView.attributedText.length)
    ).map(\.text).joined()
    #expect(quoted.contains(flowchart) && quoted.contains("Unclosed"))

    // A touch on the preview reaches it.
    let center = preview.convert(CGPoint(x: preview.bounds.midX, y: preview.bounds.midY), to: textView)
    #expect(textView.hitTest(center, with: nil)?.isDescendant(of: preview) == true)
    #expect(preview.accessibilityActivate())
}

@Test
@MainActor
func aReaderInTheMiddleKeepsTheirLineWhenADiagramAboveIsDrawn() async throws {
    let filler = (1...80).map { "Paragraph \($0)." }.joined(separator: "\n\n")
    let store = DiagramStore()
    let reader = try hostedReader(
        markdown: "```mermaid\n\(flowchart)\n```\n\n\(filler)",
        theme: ReadingTheme.paper.documentTheme,
        diagrams: store
    )
    let textView = reader.textView
    reader.coordinator.scrollViewWillBeginDragging(textView)
    textView.setContentOffset(CGPoint(x: 0, y: 1000), animated: false)
    textView.layoutIfNeeded()
    // The line at the top of the screen, as a reload finds it.
    let line = reader.coordinator.visibleUTF16(in: textView)
    let before = try distanceFromTop(ofUTF16: line, in: textView)
    #expect(line > 0)
    #expect(abs(before) < 40)

    await finish(store, diagramRequests(in: textView))
    textView.layoutIfNeeded()
    #expect(abs(textView.contentOffset.y - 1000) > 1)
    #expect(abs(try distanceFromTop(ofUTF16: line, in: textView) - before) <= 1)
}

@Test
@MainActor
func aZoomedDiagramStartsFittedAndADoubleTapTogglesIt() async throws {
    let store = DiagramStore()
    let links = (1...12).map { "    N\($0)[Node number \($0)] --> N\($0 + 1)[Node]" }.joined(separator: "\n")
    let wide = request("flowchart LR\n" + links)
    await finish(store, [wide])
    guard case .drawn(let drawing)? = store.outcome(for: wide) else {
        Issue.record("The flowchart was not drawn")
        return
    }
    let view = DiagramScrollView(drawing: drawing)
    view.frame = CGRect(x: 0, y: 0, width: 440, height: 956)
    view.layoutIfNeeded()
    #expect(view.zoomScale == view.minimumZoomScale)
    #expect(view.contentSize.width <= 440)
    #expect(view.maximumZoomScale >= 4)
    let middle = CGPoint(x: drawing.size.width / 2, y: drawing.size.height / 2)
    view.toggleZoom(at: middle, animated: false)
    #expect(view.zoomScale >= 1)
    view.toggleZoom(at: middle, animated: false)
    #expect(view.zoomScale == view.minimumZoomScale)
}

@MainActor
private func diagramRequests(in textView: UITextView) -> [DiagramRequest] {
    var requests: [DiagramRequest] = []
    let text = textView.attributedText ?? NSAttributedString()
    text.enumerateAttribute(.attachment, in: NSRange(location: 0, length: text.length)) { value, _, _ in
        if let request = (value as? DiagramAttachment)?.request { requests.append(request) }
    }
    return requests
}

@MainActor
private func distanceFromTop(of text: String, in textView: UITextView) throws -> CGFloat {
    try distanceFromTop(ofUTF16: (textView.text as NSString).range(of: text).location, in: textView)
}

@MainActor
private func distanceFromTop(ofUTF16 offset: Int, in textView: UITextView) throws -> CGFloat {
    let top = textView.contentOffset.y + textView.adjustedContentInset.top
    return try fragmentFrame(atUTF16: offset, in: textView).minY + textView.textContainerInset.top - top
}

/// Whether anything at all was drawn on the clear background.
private func hasInk(_ image: UIImage) throws -> Bool {
    let source = try #require(image.cgImage)
    let width = source.width, height = source.height
    var alpha = [UInt8](repeating: 0, count: width * height)
    alpha.withUnsafeMutableBytes { bytes in
        let context = CGContext(
            data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue
        )
        context?.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
    }
    return alpha.contains { $0 > 0 }
}
