import FerryKit
import Observation

/// Starts the local-network browse. The list of Macs is shown in a later step.
@MainActor
@Observable
final class ViewerSession {
    let browser = FerryBrowser()

    init() {
        browser.start()
    }
}
