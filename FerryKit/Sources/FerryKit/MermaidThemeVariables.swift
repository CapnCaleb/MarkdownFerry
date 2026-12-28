import Foundation

/// A reading theme's colors under the names mermaid's `base` theme reads.
///
/// The names are mermaid's public theme variables. A color can still follow appearance here.
/// The viewer resolves each one for the appearance it is drawing in.
public struct MermaidThemeVariables: Hashable, Sendable {
    /// The block the diagram is drawn on. Every other color is drawn over it.
    public var canvas: DocumentPaletteColor
    public var colors: [String: DocumentPaletteColor]

    public init(theme: DocumentTheme) {
        // A theme that glows draws its lines in the glow. The others use quiet ink.
        let line = theme.headingGlow?.color ?? theme.secondaryText
        let canvas = theme.codeBackground
        let node = theme.background
        let text = theme.text
        let rule = theme.separator

        var colors: [String: DocumentPaletteColor] = [:]
        func set(_ color: DocumentPaletteColor, _ names: String...) {
            for name in names { colors[name] = color }
        }
        set(canvas, "background", "secondaryColor", "clusterBkg", "edgeLabelBackground", "altBackground",
            "altSectionBkgColor", "rowEven", "erMarkerFill")
        set(node, "primaryColor", "tertiaryColor", "mainBkg", "actorBkg", "noteBkgColor", "labelBoxBkgColor",
            "activationBkgColor", "sectionBkgColor", "sectionBkgColor2", "taskBkgColor", "activeTaskBkgColor",
            "doneTaskBkgColor", "critBkgColor", "commitLabelBackground", "tagLabelBackground", "rowOdd",
            "packetBlockFillColor")
        set(text, "textColor", "primaryTextColor", "secondaryTextColor", "tertiaryTextColor", "nodeTextColor",
            "actorTextColor", "signalTextColor", "labelTextColor", "loopTextColor", "noteTextColor",
            "taskTextColor", "taskTextDarkColor", "taskTextOutsideColor",
            "commitLabelColor", "tagLabelColor", "classText", "labelColor", "pieTitleTextColor",
            "pieLegendTextColor", "packetStartByteColor", "packetEndByteColor", "packetLabelColor")
        set(line, "lineColor", "primaryBorderColor", "nodeBorder", "actorBorder", "actorLineColor", "signalColor",
            "labelBoxBorderColor", "activationBorderColor", "noteBorderColor", "taskBorderColor",
            "activeTaskBorderColor", "doneTaskBorderColor", "arrowheadColor", "tagLabelBorder",
            "packetBlockStrokeColor")
        set(rule, "secondaryBorderColor", "tertiaryBorderColor", "clusterBorder", "gridColor", "pieStrokeColor",
            "pieOuterStrokeColor", "radarGraticuleColor")
        set(theme.heading, "titleColor", "packetTitleColor")

        // Charts and branches need several colors that differ. The code token colors already do, and
        // each one is readable against the canvas, so the canvas is what is written on top of them.
        let syntax = theme.codeSyntax
        set(syntax.diffRemoved, "critBorderColor", "todayLineColor")
        let series = [
            syntax.keyword, syntax.string, syntax.number, syntax.type, syntax.attribute, syntax.diffRemoved,
        ]
        for index in 0..<Self.seriesCount {
            let color = series[index % series.count]
            set(color, "pie\(index + 1)", "cScale\(index)")
            set(canvas, "cScaleLabel\(index)")
        }
        for index in 0..<Self.branchCount {
            set(series[index % series.count], "git\(index)")
            set(canvas, "gitBranchLabel\(index)")
        }
        set(canvas, "pieSectionTextColor", "treemapLeafLabelColor")

        self.canvas = canvas
        self.colors = colors
    }

    private static let seriesCount = 12
    private static let branchCount = 8
}
