import UIKit
import FerryKit

/// The name this install sends in hello.
enum ViewerDeviceName {
    static var current: String {
        let fitted = FerryDeviceName.fitting(UIDevice.current.name)
        if !fitted.isEmpty {
            return fitted
        }
        switch UIDevice.current.userInterfaceIdiom {
        case .pad:
            return "iPad"
        default:
            return "iPhone"
        }
    }
}
