#if DEBUG
import FerryKit
import Foundation

/// Launch arguments that put the reader in a known place, for screenshots. Release builds do not have this file.
///
/// `simctl launch <device> com.caleb.markdownferry -MFOpenFixture <path> -MFTheme gridglow -MFScrollToHeading "Code"`
///
/// Foundation puts launch arguments in the defaults' argument domain, which lasts for the process and is
/// never written to disk. The file is read into memory the way a picked file is, and history does not record it.
enum DebugLaunchFixture {
    private static let pathKey = "MFOpenFixture"
    private static let themeKey = "MFTheme"
    private static let headingKey = "MFScrollToHeading"

    /// The title of the heading to show once the document is on screen.
    static var headingTitle: String? {
        UserDefaults.standard.string(forKey: headingKey)
    }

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
