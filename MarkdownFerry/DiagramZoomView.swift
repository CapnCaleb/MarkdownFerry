import SwiftUI
import UIKit

/// A diagram the reader opened, with the canvas it was drawn for.
struct OpenedDiagram: Identifiable {
    let id = UUID()
    var drawing: DiagramDrawing
    var canvas: UIColor
    var isDark: Bool
}

/// One diagram filling the screen. Pinch or double-tap to zoom, and drag to move around.
struct DiagramZoomView: View {
    var diagram: OpenedDiagram

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            NavigationStack {
                DiagramCanvas(diagram: diagram)
                    .ignoresSafeArea()
                    .navigationTitle(scenePhase == .active ? "Diagram" : "")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button {
                                dismiss()
                            } label: {
                                Image(systemName: "xmark")
                            }
                            .accessibilityLabel("Done")
                        }
                    }
            }
            // The app switcher's picture must not show the document. See 0008.
            if scenePhase != .active {
                Color(uiColor: diagram.canvas)
                    .ignoresSafeArea()
                    .accessibilityHidden(true)
            }
        }
        .preferredColorScheme(diagram.isDark ? .dark : .light)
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
final class DiagramScrollView: UIScrollView, UIScrollViewDelegate {
    private let drawingView: DiagramTiledView
    private let drawingSize: CGSize
    private var fittedArea = CGSize.zero

    private enum Zoom {
        /// A tiny diagram opens at most this much larger than it was laid out.
        static let largestFit: CGFloat = 2
        /// Four times the size the diagram was laid out at, where its text is body size.
        static let maximum: CGFloat = 4
        /// How far past the fitted size a double-tap goes, at the least.
        static let doubleTap: CGFloat = 2.5
    }

    init(drawing: DiagramDrawing) {
        drawingSize = drawing.size
        drawingView = DiagramTiledView(drawing: drawing)
        super.init(frame: .zero)
        delegate = self
        contentInsetAdjustmentBehavior = .never
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        decelerationRate = .fast
        addSubview(drawingView)
        contentSize = drawingSize
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(doubleTapped))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)
    }

    required init?(coder: NSCoder) {
        nil
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        drawingView
    }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        center()
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        fitIfNeeded()
    }

    @objc private func doubleTapped(_ tap: UITapGestureRecognizer) {
        toggleZoom(at: tap.location(in: drawingView), animated: true)
    }

    /// Zooms in around a point of the drawing, or back out to the fitted size.
    func toggleZoom(at point: CGPoint, animated: Bool) {
        guard zoomScale <= minimumZoomScale * 1.05 else {
            setZoomScale(minimumZoomScale, animated: animated)
            return
        }
        zoom(to: min(max(minimumZoomScale * Zoom.doubleTap, 1), maximumZoomScale), at: point, animated: animated)
    }

    func zoom(to scale: CGFloat, at point: CGPoint, animated: Bool) {
        let size = CGSize(width: bounds.width / scale, height: bounds.height / scale)
        zoom(
            to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height),
            animated: animated
        )
    }

    /// Fits the drawing when the visible area changes. A reader who has zoomed in keeps that scale.
    private func fitIfNeeded() {
        let area = visibleArea
        guard area.width > 0, area.height > 0, area != fittedArea else { return }
        let wasFitted = fittedArea == .zero || zoomScale <= minimumZoomScale * 1.05
        fittedArea = area
        let fit = min(area.width / drawingSize.width, area.height / drawingSize.height, Zoom.largestFit)
        minimumZoomScale = fit
        maximumZoomScale = max(Zoom.maximum, fit * Zoom.maximum)
        if wasFitted {
            zoomScale = fit
        }
        center()
        #if DEBUG
        if let scale = DebugLaunchFixture.diagramZoom {
            zoom(to: scale, at: CGPoint(x: drawingSize.width / 2, y: drawingSize.height / 2), animated: false)
        }
        #endif
    }

    private var visibleArea: CGSize {
        CGSize(
            width: bounds.width - safeAreaInsets.left - safeAreaInsets.right - ViewerLayout.padding * 2,
            height: bounds.height - safeAreaInsets.top - safeAreaInsets.bottom - ViewerLayout.padding * 2
        )
    }

    /// Insets keep a drawing smaller than the screen in the middle, and a larger one clear of the bars.
    private func center() {
        let area = visibleArea
        let extraX = max((area.width - contentSize.width) / 2, 0) + ViewerLayout.padding
        let extraY = max((area.height - contentSize.height) / 2, 0) + ViewerLayout.padding
        let insets = UIEdgeInsets(
            top: safeAreaInsets.top + extraY,
            left: safeAreaInsets.left + extraX,
            bottom: safeAreaInsets.bottom + extraY,
            right: safeAreaInsets.right + extraX
        )
        guard contentInset != insets else { return }
        contentInset = insets
        if contentSize.width <= area.width { contentOffset.x = -insets.left }
        if contentSize.height <= area.height { contentOffset.y = -insets.top }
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
