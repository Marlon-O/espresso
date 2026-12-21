import ServiceManagement

/// Always reports what macOS says, never what was last requested.
@MainActor
enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    /// Returns a message for the user if the change didn't take effect.
    static func set(_ enabled: Bool) -> String? {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            if SMAppService.mainApp.status != .requiresApproval {
                return "macOS couldn't update the login item: \(error.localizedDescription)"
            }
        }
        if enabled, SMAppService.mainApp.status == .requiresApproval {
            return "macOS needs your approval. Turn on Espresso in System Settings → General → Login Items."
        }
        return nil
    }
}
