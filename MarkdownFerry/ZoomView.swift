import SwiftUI
import UIKit

/// One block of the document filling the screen: a diagram, or a table.
struct ZoomCover<Content: View>: View {
    var title: String
    var canvas: UIColor
    /// Nil follows the device.
    var colorScheme: ColorScheme?
    @ViewBuilder var content: Content

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            NavigationStack {
                content
                    .ignoresSafeArea()
                    .navigationTitle(scenePhase == .active ? title : "")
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
                Color(uiColor: canvas)
                    .ignoresSafeArea()
                    .accessibilityHidden(true)
            }
        }
        .preferredColorScheme(colorScheme)
    }
}

/// Zooms and scrolls one view in both directions, clear of the bars. Smaller than the screen, it is centered.
class ZoomingScrollView: UIScrollView, UIScrollViewDelegate {
    /// How a kind of content opens, and how far it goes.
    struct Limits {
        /// A small view opens at most this much larger than it was laid out.
        var largestFit: CGFloat
        /// False opens a view that is larger than the screen at its own size, at its top left corner.
        var opensFitted: Bool
        /// Times the laid-out size.
        var maximum: CGFloat = 4
    }

    let zoomedView: UIView
    private let limits: Limits
    private var laidOutSize: CGSize
    private var fittedArea = CGSize.zero
    /// The scale it opens at, and goes back to.
    private(set) var restingScale: CGFloat = 1

    init(_ view: UIView, limits: Limits) {
        zoomedView = view
        self.limits = limits
        laidOutSize = view.bounds.size
        super.init(frame: .zero)
        delegate = self
        contentInsetAdjustmentBehavior = .never
        decelerationRate = .fast
        addSubview(view)
        contentSize = laidOutSize
    }

    required init?(coder: NSCoder) {
        nil
    }

    /// The size to lay the view out at for the space on screen. It stays the same unless a subclass says otherwise.
    func laidOutSize(for area: CGSize) -> CGSize {
        laidOutSize
    }

    /// The visible area changed, and the view has been fitted to it.
    func didFit() {}

    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        zoomedView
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

    var isAtRest: Bool {
        abs(zoomScale - restingScale) <= restingScale * 0.05
    }

    func zoom(to scale: CGFloat, at point: CGPoint, animated: Bool) {
        let size = CGSize(width: bounds.width / scale, height: bounds.height / scale)
        zoom(
            to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height),
            animated: animated
        )
    }

    /// Fits the view when the visible area changes. A reader who has zoomed keeps that scale.
    private func fitIfNeeded() {
        let area = visibleArea
        guard area.width > 0, area.height > 0, area != fittedArea else { return }
        let isOpening = fittedArea == .zero
        let wasAtRest = isOpening || isAtRest
        let scale = zoomScale
        fittedArea = area
        let size = laidOutSize(for: area)
        if size != laidOutSize {
            // A frame can only be set while nothing is zoomed.
            minimumZoomScale = min(minimumZoomScale, 1)
            maximumZoomScale = max(maximumZoomScale, 1)
            zoomScale = 1
            laidOutSize = size
            zoomedView.frame = CGRect(origin: .zero, size: size)
            contentSize = size
        }
        guard size.width > 0, size.height > 0 else { return }
        let fit = min(area.width / size.width, area.height / size.height, limits.largestFit)
        restingScale = limits.opensFitted ? fit : max(fit, 1)
        minimumZoomScale = fit
        maximumZoomScale = max(limits.maximum, fit * limits.maximum)
        zoomScale = wasAtRest ? restingScale : min(max(scale, minimumZoomScale), maximumZoomScale)
        center()
        if isOpening, !limits.opensFitted {
            contentOffset = CGPoint(x: -contentInset.left, y: -contentInset.top)
        }
        didFit()
    }

    private var visibleArea: CGSize {
        CGSize(
            width: bounds.width - safeAreaInsets.left - safeAreaInsets.right - ViewerLayout.padding * 2,
            height: bounds.height - safeAreaInsets.top - safeAreaInsets.bottom - ViewerLayout.padding * 2
        )
    }

    /// Insets keep a view smaller than the screen in the middle, and a larger one clear of the bars.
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
