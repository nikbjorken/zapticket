import AppKit

MainActor.assumeIsolated {
    #if DEBUG
    DebugSnapshot.runIfRequested()
    #endif
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
}
