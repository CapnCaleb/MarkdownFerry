#if DEBUG
import FerryKit
import Foundation
import Network

/// Launch arguments that put the reader in a known place, for screenshots. Release builds do not have this file.
///
/// `simctl launch <device> com.caleb.markdownferry -MFOpenFixture <path> -MFTheme gridglow -MFScrollToHeading "Code"`
/// `-MFOpenDiagram 1` opens the first diagram full screen, and `-MFDiagramZoom 1.5` zooms into its center.
///
/// `-MFMac "Office Mac,<device id>,<port>"` lists a server on this computer without Bonjour. Pairing is unchanged.
///
/// Foundation puts launch arguments in the defaults' argument domain, which lasts for the process and is
/// never written to disk. The file is read into memory the way a picked file is, and history does not record it.
enum DebugLaunchFixture {
    private static let pathKey = "MFOpenFixture"
    private static let themeKey = "MFTheme"
    private static let headingKey = "MFScrollToHeading"
    private static let diagramKey = "MFOpenDiagram"
    private static let zoomKey = "MFDiagramZoom"

    /// The title of the heading to show once the document is on screen.
    static var headingTitle: String? {
        UserDefaults.standard.string(forKey: headingKey)
    }

    /// Which diagram to open full screen once it is drawn, counting from 1. It is handed out once.
    static func takeDiagramNumber(ifDrawn isDrawn: (Int) -> Bool) -> Int? {
        let number = UserDefaults.standard.integer(forKey: diagramKey)
        guard number > 0, !openedDiagram, isDrawn(number) else { return nil }
        openedDiagram = true
        return number
    }

    /// How far to zoom the opened diagram, as a multiple of its laid-out size.
    static var diagramZoom: CGFloat? {
        let scale = UserDefaults.standard.double(forKey: zoomKey)
        return scale > 0 ? scale : nil
    }

    /// A server on the loopback address, for a simulator on the same computer.
    static let macs: [DiscoveredMac] = {
        let parts = (UserDefaults.standard.string(forKey: "MFMac") ?? "").split(separator: ",").map(String.init)
        guard parts.count == 3, let id = UUID(uuidString: parts[1]), let port = NWEndpoint.Port(parts[2]) else { return [] }
        return [DiscoveredMac(
            deviceID: FerryDeviceID(rawValue: id),
            name: parts[0],
            endpoint: .hostPort(host: "127.0.0.1", port: port)
        )]
    }()

    private static var openedDiagram = false

    /// Opens the fixture the arguments name. Nil when there is none, or it cannot be read.
    static func open(in session: ViewerSession) -> DocumentWindowID? {
        guard let path = UserDefaults.standard.string(forKey: pathKey),
              let data = try? Data(contentsOf: URL(filePath: path), options: .uncached) else {
            return nil
        }
        overlayTheme()
        return session.openLocal(
            title: URL(filePath: path).lastPathComponent,
            markdown: String(decoding: data, as: UTF8.self)
        )
    }

    /// Puts the requested theme over the saved one for this process. The saved identifier is unchanged.
    private static func overlayTheme() {
        let defaults = UserDefaults.standard
        guard let name = defaults.string(forKey: themeKey)?.lowercased(), ReadingTheme(rawValue: name) != nil else {
            return
        }
        var arguments = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        arguments[ReadingThemePreference.storageKey] = name
        defaults.removeVolatileDomain(forName: UserDefaults.argumentDomain)
        defaults.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
    }
}
#endif
