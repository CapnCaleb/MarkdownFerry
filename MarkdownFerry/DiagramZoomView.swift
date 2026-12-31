import SwiftUI
import UIKit

/// A diagram the reader opened, with the canvas it was drawn for.
struct OpenedDiagram: Identifiable {
    let id = UUID()
    var drawing: DiagramDrawing
    var canvas: UIColor
    var isDark: Bool
}

/// One diagram filling the screen. Pinch or double-tap to zoom, and drag to move around. See ``ZoomCover``.
struct DiagramZoomView: View {
    var diagram: OpenedDiagram

    var body: some View {
        ZoomCover(title: "Diagram", canvas: diagram.canvas, colorScheme: diagram.isDark ? .dark : .light) {
            DiagramCanvas(diagram: diagram)
        }
    }
}

private struct DiagramCanvas: UIViewRepresentable {
    var diagram: OpenedDiagram

    func makeUIView(context: Context) -> DiagramScrollView {
        let view = DiagramScrollView(drawing: diagram.drawing)
        view.backgroundColor = diagram.canvas
        return view
    }

    func updateUIView(_ view: DiagramScrollView, context: Context) {}
}

/// Zooms one drawing. It opens fitted to the screen and centered.
final class DiagramScrollView: ZoomingScrollView {
    /// How far past the fitted size a double-tap goes, at the least.
    private static let doubleTapScale: CGFloat = 2.5

    init(drawing: DiagramDrawing) {
        // Four times the size the diagram was laid out at, where its text is body size.
        super.init(DiagramTiledView(drawing: drawing), limits: Limits(largestFit: 2, opensFitted: true, maximum: 4))
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(doubleTapped))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)
    }

    required init?(coder: NSCoder) {
        nil
    }

    @objc private func doubleTapped(_ tap: UITapGestureRecognizer) {
        toggleZoom(at: tap.location(in: zoomedView), animated: true)
    }

    /// Zooms in around a point of the drawing, or back out to the fitted size.
    func toggleZoom(at point: CGPoint, animated: Bool) {
        guard isAtRest else {
            setZoomScale(restingScale, animated: animated)
            return
        }
        zoom(to: min(max(restingScale * Self.doubleTapScale, 1), maximumZoomScale), at: point, animated: animated)
    }

    override func didFit() {
        #if DEBUG
        if let scale = DebugLaunchFixture.diagramZoom {
            let size = zoomedView.bounds.size
            zoom(to: scale, at: CGPoint(x: size.width / 2, y: size.height / 2), animated: false)
        }
        #endif
    }
}

/// Draws the page in tiles at the resolution of the current zoom, away from the main thread.
private final class DiagramTiledView: UIView {
    override class var layerClass: AnyClass { DiagramTiledLayer.self }

    init(drawing: DiagramDrawing) {
        super.init(frame: CGRect(origin: .zero, size: drawing.size))
        isOpaque = false
        backgroundColor = .clear
        isAccessibilityElement = true
        accessibilityLabel = "Diagram"
        accessibilityTraits = .image
        (layer as? DiagramTiledLayer)?.show(drawing)
    }

    required init?(coder: NSCoder) {
        nil
    }
}

private nonisolated final class DiagramTiledLayer: CATiledLayer {
    /// Set once, before the first tile is asked for.
    private nonisolated(unsafe) var drawing: DiagramDrawing?

    /// Halvings and doublings of the laid-out size that get their own tiles.
    private static let smaller = 5
    private static let larger = 3
    private static let tile = CGSize(width: 1024, height: 1024)

    func show(_ drawing: DiagramDrawing) {
        self.drawing = drawing
        levelsOfDetail = Self.smaller + Self.larger
        levelsOfDetailBias = Self.larger
        tileSize = Self.tile
        setNeedsDisplay()
    }

    override class func fadeDuration() -> CFTimeInterval { 0 }

    override func draw(in context: CGContext) {
        guard let drawing else { return }
        drawing.draw(in: context, size: drawing.size)
    }
}
