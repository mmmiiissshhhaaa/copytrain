import Foundation
import ServiceManagement

/// "Open at login", on by default.
enum LoginItem {
    private static let key = "openAtLogin"

    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: key)
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("CopyTrain: couldn't change open at login: \(error.localizedDescription)")
        }
    }

    /// Registers at launch unless it was turned off. If it was switched off in
    /// System Settings the status is "requires approval", which is left alone.
    static func applyAtLaunch() {
        let wanted = UserDefaults.standard.object(forKey: key) as? Bool ?? true
        let status = SMAppService.mainApp.status
        if wanted, status == .notRegistered || status == .notFound { set(true) }
        NSLog("CopyTrain: open at login is \(isOn ? "on" : "off")")
    }
}
