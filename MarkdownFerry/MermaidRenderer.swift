import FerryKit
import Synchronization
import UIKit
import WebKit

/// One diagram to draw: its source, and the colors already resolved for the appearance it is drawn in.
nonisolated struct DiagramRequest: Hashable, Sendable {
    var source: String
    /// Mermaid theme variable names to `#RRGGBB`.
    var variables: [String: String]
    var isDark: Bool
}

extension DiagramRequest {
    init(source: String, theme: DocumentTheme, style: UIUserInterfaceStyle) {
        let mapped = MermaidThemeVariables(theme: theme)
        let traits = UITraitCollection(userInterfaceStyle: style)
        let canvas = DocumentTextDrawing.uiColor(mapped.canvas).resolvedColor(with: traits)
        self.source = source
        variables = mapped.colors.mapValues { color in
            DocumentTextDrawing.uiColor(color).resolvedColor(with: traits).hex(over: canvas)
        }
        isDark = canvas.luminance < 0.5
    }
}

private extension UIColor {
    var channels: (red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return (red, green, blue, alpha)
    }

    var luminance: CGFloat {
        let color = channels
        return 0.2126 * color.red + 0.7152 * color.green + 0.0722 * color.blue
    }

    /// Flattened onto `canvas`. A system color can be translucent, and crossing lines would show through.
    func hex(over canvas: UIColor) -> String {
        let top = channels
        let bottom = canvas.channels
        func byte(_ over: CGFloat, _ under: CGFloat) -> Int {
            let blended = over * top.alpha + under * (1 - top.alpha)
            return Int((min(max(blended, 0), 1) * 255).rounded())
        }
        return String(
            format: "#%02X%02X%02X",
            byte(top.red, bottom.red), byte(top.green, bottom.green), byte(top.blue, bottom.blue)
        )
    }
}

/// A drawn diagram: one page of vector PDF, in memory. It stays sharp at any scale.
nonisolated final class DiagramDrawing: Sendable {
    let size: CGSize
    /// Tiles and previews draw from different threads. One page is not drawn by two of them at once.
    private let page: Mutex<Page>

    private struct Page: @unchecked Sendable {
        let page: CGPDFPage
    }

    init?(pdf: Data) {
        guard let provider = CGDataProvider(data: pdf as CFData),
              let document = CGPDFDocument(provider),
              let page = document.page(at: 1) else {
            return nil
        }
        let size = page.getBoxRect(.mediaBox).size
        guard size.width >= 1, size.height >= 1 else { return nil }
        self.size = size
        self.page = Mutex(Page(page: page))
    }

    /// Draws the whole diagram into `size` points of a context whose origin is at the top left.
    func draw(in context: CGContext, size target: CGSize) {
        context.saveGState()
        context.translateBy(x: 0, y: target.height)
        context.scaleBy(x: target.width / size.width, y: -target.height / size.height)
        page.withLock { context.drawPDFPage($0.page) }
        context.restoreGState()
    }

    @concurrent
    func image(size target: CGSize, scale: CGFloat) async -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        return UIGraphicsImageRenderer(size: target, format: format).image { context in
            draw(in: context.cgContext, size: target)
        }
    }
}

nonisolated enum MermaidError: Error {
    /// The bundled script, the page, or its network rules could not be set up.
    case unavailable
    /// Mermaid could not read the source, or drew nothing.
    case undrawable
}

/// Draws diagrams with the bundled mermaid.js in a web view nobody sees.
///
/// Parsing and layout happen in WebKit's own process. The page cannot reach the network: a rule list
/// blocks every load, the page's policy allows none, and navigation away from it is refused. The data
/// store is not persistent. Errors carry no text, because mermaid quotes the source in its messages.
@MainActor
final class MermaidRenderer: NSObject, WKNavigationDelegate {
    let webView: WKWebView
    private var loading: CheckedContinuation<Bool, Never>?
    private var drawing: CheckedContinuation<CGRect?, Never>?

    /// Larger than any real diagram takes. A source that never finishes cannot hold a process open.
    private static let timeLimit: Duration = .seconds(20)
    /// PDF pages stop here. A larger diagram is scaled down to fit. It is still vector.
    private static let largestSide: CGFloat = 14_000
    private static let viewport = CGRect(x: 0, y: 0, width: 1024, height: 1024)

    static let page = """
    <!doctype html><html><head><meta charset="utf-8">
    <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'">
    <meta name="viewport" content="width=1024, initial-scale=1">
    <style>html,body{margin:0;padding:0;background:transparent}svg{display:block}</style>
    </head><body></body></html>
    """

    static let blockEverything = """
    [{"trigger":{"url-filter":".*"},"action":{"type":"block"}}]
    """

    /// Loads the page and the script. Without its network rules the page is never made.
    static func open() async throws(MermaidError) -> MermaidRenderer {
        guard let script = await bundledScript(), let rules = await networkRules() else {
            throw .unavailable
        }
        let renderer = MermaidRenderer(script: script, rules: rules)
        guard await renderer.load() else { throw .unavailable }
        return renderer
    }

    private init(script: String, rules: WKContentRuleList) {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.userContentController.add(rules)
        configuration.userContentController.addUserScript(
            WKUserScript(source: script, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
        )
        webView = WKWebView(frame: Self.viewport, configuration: configuration)
        super.init()
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.navigationDelegate = self
    }

    private func load() async -> Bool {
        await withCheckedContinuation { continuation in
            loading = continuation
            webView.loadHTMLString(Self.page, baseURL: nil)
        }
    }

    /// True once the page stopped answering. The owner drops this renderer, which ends its process.
    private(set) var isSpent = false

    func render(_ request: DiagramRequest) async throws(MermaidError) -> DiagramDrawing {
        guard !isSpent else { throw .unavailable }
        guard let box = await boxOfDrawnDiagram(request) else { throw .undrawable }
        let configuration = WKPDFConfiguration()
        configuration.rect = box
        configuration.allowTransparentBackground = true
        guard let pdf = try? await webView.pdf(configuration: configuration),
              let drawing = DiagramDrawing(pdf: pdf) else {
            throw .undrawable
        }
        return drawing
    }

    /// Where the page drew the diagram. Nil when mermaid rejected it, or did not finish in time.
    private func boxOfDrawnDiagram(_ request: DiagramRequest) async -> CGRect? {
        // A script that never returns cannot be cancelled, so the wait for it is what ends.
        let limit = Task { [weak self] in
            try await Task.sleep(for: Self.timeLimit, clock: .suspending)
            self?.isSpent = true
            self?.finishDrawing(nil)
        }
        defer { limit.cancel() }
        return await withCheckedContinuation { continuation in
            drawing = continuation
            webView.callAsyncJavaScript(
                Self.drawScript,
                arguments: [
                    "source": request.source,
                    "variables": request.variables,
                    "dark": request.isDark,
                    "largest": Self.largestSide,
                ],
                in: nil,
                in: .page
            ) { [weak self] result in
                guard let box = (try? result.get()) as? [Double], box.count == 2,
                      box.allSatisfy({ $0.isFinite && $0 >= 1 }) else {
                    self?.finishDrawing(nil)
                    return
                }
                self?.finishDrawing(CGRect(x: 0, y: 0, width: box[0], height: box[1]))
            }
        }
    }

    /// Returns `[width, height]`, or null when mermaid rejects the source.
    private static let drawScript = """
    document.body.replaceChildren();
    try {
        // Bar and line charts read their colors as one list, not as numbered names.
        const series = Object.keys(variables).filter(name => /^pie\\d+$/.test(name))
            .sort((a, b) => a.slice(3) - b.slice(3)).map(name => variables[name]);
        mermaid.initialize({
            startOnLoad: false,
            securityLevel: 'strict',
            suppressErrorRendering: true,
            theme: 'base',
            darkMode: dark,
            fontFamily: '-apple-system, sans-serif',
            themeVariables: {
                ...variables, plotColorArray: series, darkMode: dark, fontFamily: '-apple-system, sans-serif'
            }
        });
        const { svg } = await mermaid.render('diagram', source);
        document.body.innerHTML = svg;
        const drawn = document.querySelector('svg');
        const box = drawn.viewBox.baseVal;
        const scale = Math.min(1, largest / Math.max(box.width, box.height));
        const width = Math.ceil(box.width * scale), height = Math.ceil(box.height * scale);
        drawn.style.maxWidth = 'none';
        drawn.style.width = width + 'px';
        drawn.style.height = height + 'px';
        return [width, height];
    } catch {
        return null;
    }
    """

    @concurrent
    private static func bundledScript() async -> String? {
        guard let url = Bundle.main.url(forResource: "mermaid.min", withExtension: "js") else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }

    /// The compiled rules are the app's own. They hold nothing from a document.
    private static func networkRules() async -> WKContentRuleList? {
        try? await WKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: "block-everything",
            encodedContentRuleList: blockEverything
        )
    }

    private func finishDrawing(_ box: CGRect?) {
        drawing?.resume(returning: box)
        drawing = nil
    }

    private func finishLoading(_ loaded: Bool) {
        loading?.resume(returning: loaded)
        loading = nil
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction
    ) async -> WKNavigationActionPolicy {
        // The one navigation is the page itself, while it loads.
        loading != nil && navigationAction.request.url?.absoluteString == "about:blank" ? .allow : .cancel
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        finishLoading(true)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        finishLoading(false)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        finishLoading(false)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        isSpent = true
        finishDrawing(nil)
        finishLoading(false)
    }
}
