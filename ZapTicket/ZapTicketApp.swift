//
//  ZapTicketApp.swift
//
//  Created on 2025-06-25.
//  You can run this complete file in Xcode by creating a new macOS App project
//  and replacing the contents of the main App file.
//
//  NOTE: This version uses the Carbon framework to register a global hotkey,
//  which does NOT require the user to grant Accessibility permissions.

import SwiftUI
import AppKit
import Carbon // Needed for the permission-less global hotkey API
import TelemetryDeck


// A custom notification name for reliably opening the window.
extension Notification.Name {
    static let toggleZapTicketWindow = Notification.Name("com.zapticket.toggleZapTicketWindow")
    // ADDED: Notification to tell the view to clear its state and focus.
    static let clearAndFocusInput = Notification.Name("com.zapticket.clearAndFocusInput")
    // ADDED: Notification to tell AppDelegate to re-register the hotkey.
    static let hotkeyDidChange = Notification.Name("com.zapticket.hotkeyDidChange")
    // NEW: Notification to signal that Jira credentials have changed.
    static let jiraCredentialsDidChange = Notification.Name("com.zapticket.jiraCredentialsDidChange")
}

extension Bundle {
    var appVersion: String {
        return infoDictionary?["CFBundleShortVersionString"] as? String ?? "N/A"
    }

    var appBuild: String {
        return infoDictionary?["CFBundleVersion"] as? String ?? "N/A"
    }
}


// MARK: - Core Application
@main
struct ZapTicketApp: App {
    // We use the AppDelegate to set up the global hotkey monitoring
    // as soon as the app finishes launching.
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    init() {
        let config = TelemetryDeck.Config(appID: "92D514C5-C116-42C9-BA56-829555C47178")
        TelemetryDeck.initialize(config: config)
        TelemetryDeck.signal("app.start")
    }
    
    var body: some Scene {
        // This is a menu bar app, so its main scene is a MenuBarExtra.
        MenuBarExtra("ZapTicket", systemImage: "bolt.circle.fill") {
            SettingsView() // The view that appears when you click the menu bar icon.
        }
        .menuBarExtraStyle(.window)
        .commands {
            // This adds a standard menu item with a keyboard shortcut.
            // It will be active when the app has focus, even without Accessibility permissions.
            CommandMenu("Actions") {
                Button("Open ZapTicket") {
                    // Post a notification instead of calling the delegate directly.
                    // This is a more robust way to communicate within the app.
                    NotificationCenter.default.post(name: .toggleZapTicketWindow, object: nil)
                }
            }
        }
    }
}

// MARK: - App Delegate for Global Hotkey
class AppDelegate: NSObject, NSApplicationDelegate {
    private var hotKeyRef: EventHotKeyRef?
    
    // ADDED: Reference to the event handler itself, so it can be removed.
    private var eventHandlerRef: EventHandlerRef?
    
    // This window will hold our main UI.
    var zapTicketWindow: NSWindow?
    
    // ADDED: Stored hotkey properties using AppStorage
    @AppStorage("hotkeyCarbonKeyCode") private var hotkeyCarbonKeyCode: Int = Int(kVK_Space)
    @AppStorage("hotkeyCarbonModifiers") private var hotkeyCarbonModifiers: Int = Int(cmdKey | shiftKey)
    
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Create the window but keep it hidden initially.
        setupZapTicketWindow()
        
        // Register the global hotkey using the Carbon API.
        registerHotkey()
        
        // Add an observer to hide the window when the app is no longer active (e.g., user clicks away).
        NotificationCenter.default.addObserver(self, selector: #selector(appDidResignActive), name: NSApplication.didResignActiveNotification, object: nil)
        
        // Add an observer to listen for the menu item's notification.
        NotificationCenter.default.addObserver(self, selector: #selector(toggleZapTicketWindow), name: .toggleZapTicketWindow, object: nil)
        
        // ADDED: Observer for hotkey changes from SettingsView
        NotificationCenter.default.addObserver(self, selector: #selector(handleHotkeyDidChange), name: .hotkeyDidChange, object: nil)
    }
    
    private func setupZapTicketWindow() {
        // Create the SwiftUI view for the main input.
        let zapTicketView = ZapTicketView(closeAction: { [weak self] in
            self?.toggleZapTicketWindow()
        })
        
        // Use our custom FocusableWindow subclass.
        let window = FocusableWindow(
            contentRect: .zero,
            styleMask: [.borderless], // No title bar or borders
            backing: .buffered,
            defer: false
        )
        
        window.center() // Center it on the screen.
        window.isOpaque = false
        window.backgroundColor = .clear // Make window background transparent.
        window.contentView = NSHostingView(rootView: zapTicketView)
        window.level = .floating // Always stay on top of other windows.
        window.collectionBehavior = .canJoinAllSpaces // Visible on all virtual desktops.
        
        // Make the window draggable by clicking and dragging its background.
        window.isMovableByWindowBackground = true
        
        self.zapTicketWindow = window
    }
    
    private func registerHotkey() {
        // Unregister any existing hotkey first before registering a new one
        if let existingHotKeyRef = self.hotKeyRef {
            UnregisterEventHotKey(existingHotKeyRef)
            self.hotKeyRef = nil
        }
        
        
        // ADDED: Remove existing event handler before installing a new one
        if let existingEventHandlerRef = self.eventHandlerRef {
            RemoveEventHandler(existingEventHandlerRef)
            self.eventHandlerRef = nil
        }
        
        var hotKeyID = EventHotKeyID()
        hotKeyID.signature = FourCharCode("zapt".utf16.reduce(0, {$0 << 8 + UInt32($1)})) // Unique signature
        hotKeyID.id = 1 // Unique ID for this hotkey
        
        var eventType = EventTypeSpec()
        eventType.eventClass = OSType(kEventClassKeyboard)
        eventType.eventKind = OSType(kEventHotKeyPressed)
        
        // Install the event handler on the main event loop
        InstallEventHandler(GetApplicationEventTarget(), { (nextHandler, event, userData) -> OSStatus in
            // This is the C-style callback function.
            // We retrieve the AppDelegate instance from userData.
            let appDelegate = Unmanaged<AppDelegate>.fromOpaque(userData!).takeUnretainedValue()
            // And call our instance method.
            DispatchQueue.main.async {
                appDelegate.toggleZapTicketWindow()
            }
            return noErr
        }, 1, &eventType, Unmanaged.passUnretained(self).toOpaque(), nil)
        
        // Register the hotkey using the stored values from AppStorage
        RegisterEventHotKey(UInt32(hotkeyCarbonKeyCode), UInt32(hotkeyCarbonModifiers), hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef)
        print("Registered hotkey: KeyCode=\(hotkeyCarbonKeyCode), Modifiers=\(hotkeyCarbonModifiers)")
    }
    
    @objc func toggleZapTicketWindow() {
        guard let window = zapTicketWindow else { return }
        
        // Added animation for showing and hiding the window.
        if window.isVisible {
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.2
                window.animator().alphaValue = 0
            }, completionHandler: {
                window.orderOut(nil)
            })
        } else {
            TelemetryDeck.signal("app.invoked")
            
            // MODIFIED: Post notification to clear input before showing the window.
            NotificationCenter.default.post(name: .clearAndFocusInput, object: nil)
            
            NSApp.activate(ignoringOtherApps: true)
            window.center()
            window.alphaValue = 0 // Start transparent
            window.makeKeyAndOrderFront(nil)
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.2
                window.animator().alphaValue = 1.0
            })
        }
    }
    
    @objc private func appDidResignActive() {
        if let window = zapTicketWindow, window.isVisible {
            toggleZapTicketWindow()
        }
    }
    
    // ADDED: Handle hotkey change notification to re-register the hotkey
    @objc private func handleHotkeyDidChange() {
        registerHotkey() // Re-register with the new hotkey from AppStorage
    }
    
    func applicationWillTerminate(_ aNotification: Notification) {
        // Unregister the hotkey when the app is about to close.
        if let hotKeyRef = self.hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
        }
        
        // ADDED: Remove the event handler on termination
        if let existingEventHandlerRef = self.eventHandlerRef {
            RemoveEventHandler(existingEventHandlerRef)
        }
    }
    
    deinit {
        NotificationCenter.default.removeObserver(self)
    }
}

// MARK: - Custom Window for Focus
// A custom NSWindow subclass that overrides `canBecomeKey` to return true.
// This is essential for a borderless window from a background app to receive keyboard input.
class FocusableWindow: NSWindow {
    override var canBecomeKey: Bool {
        return true
    }
}


// MARK: - Settings View (for Menu Bar)
struct SettingsView: View {
    // MODIFIED: Jira email and API token now stored in Keychain.
    @State private var jiraEmail: String = ""
    @State private var jiraApiToken: String = ""
    @State private var originalJiraEmail: String = ""
    @State private var originalJiraApiToken: String = ""
    @State private var selectedProjectKey: String = ""
    
    
    @AppStorage("jiraDomain") private var jiraDomain: String = ""
    @AppStorage("defaultProjectKey") var defaultProjectKey: String = ""
    
    // ADDED: Hotkey storage properties
    @AppStorage("hotkeyCarbonKeyCode") private var hotkeyCarbonKeyCode: Int = Int(kVK_Space)
    @AppStorage("hotkeyCarbonModifiers") private var hotkeyCarbonModifiers: Int = Int(cmdKey | shiftKey)
    
    @State private var isRecordingHotkey: Bool = false
    @State private var currentHotkeyString: String = "Cmd + Shift + Space" // Initial display
    
    func saveCredentials() {
        let credentials = Credentials(email: jiraEmail, apiToken: jiraApiToken)
        KeychainService.shared.save(credentials: credentials)
        NotificationCenter.default.post(name: .jiraCredentialsDidChange, object: nil)
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text("ZapTicket Settings")
                .font(.title2)
                .fontWeight(.bold)
            
            Text("Enter your Jira credentials. These are stored securely in your keychain.")
                .font(.caption)
                .foregroundColor(.secondary)
            
            VStack {
                TextField("Jira Domain (e.g., your-company.jira.com)", text: $jiraDomain).onDisappear {
                    if jiraEmail != originalJiraEmail || jiraApiToken != originalJiraApiToken {
                        saveCredentials()
                    } else {
                        print("No changes detected, skipping save")
                    }
                }
                TextField("Atlassian Account Email", text: $jiraEmail)
                SecureField("Jira API Token", text: $jiraApiToken)
            }
            .textFieldStyle(RoundedBorderTextFieldStyle())
            
            Divider()
            /*
            Text("If you usually work within one and the same project, you can enter a default Jira project here that will automatically be pre-filled when you invoke ZapTicket.")
                .font(.caption)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
            
            VStack {
                TextField("Default pre-filled Jira project", text: $defaultProjectKey)
            }
            .textFieldStyle(RoundedBorderTextFieldStyle())
            
            Divider()
            */
            // ADDED: Hotkey Section
            VStack(alignment: .leading) {
                Text("Global Hotkey").fontWeight(.semibold)
                HStack {
                    Text("Current:")
                    // Display the current hotkey combination
                    Text(currentHotkeyString)
                        .font(.headline)
                        .padding(.vertical, 4)
                        .padding(.horizontal, 8)
                        .background(Material.ultraThin)
                        .cornerRadius(5)
                    
                    Spacer()
                    
                    Button(action: {
                        isRecordingHotkey.toggle()
                        if isRecordingHotkey {
                            // Clear display when starting recording to indicate user input is expected
                            currentHotkeyString = "Press desired hotkey..."
                        }
                    }) {
                        Text(isRecordingHotkey ? "Stop Recording" : "Change")
                    }
                    .buttonStyle(.borderedProminent)
                }
                
                // Overlay for capturing hotkey input when recording is active
                if isRecordingHotkey {
                    HotkeyRecorderView(
                        isRecording: $isRecordingHotkey,
                        onHotkeyRecorded: { keyCode, modifiers in
                            // Update AppStorage with the new hotkey
                            self.hotkeyCarbonKeyCode = Int(keyCode)
                            self.hotkeyCarbonModifiers = Int(modifiers)
                            // Update the display string
                            self.currentHotkeyString = hotkeyString(keyCode: keyCode, modifiers: modifiers)
                            // Notify AppDelegate to re-register the hotkey
                            NotificationCenter.default.post(name: .hotkeyDidChange, object: nil)
                        }
                    )
                    // Make it cover the entire settings view to capture all key presses
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.black.opacity(0.3).ignoresSafeArea()) // Dim background
                    .onAppear {
                        // Initialize with current stored value when the recorder appears
                        self.currentHotkeyString = hotkeyString(
                            keyCode: UInt32(hotkeyCarbonKeyCode),
                            modifiers: UInt32(hotkeyCarbonModifiers)
                        )
                    }
                }
            }
            .padding(.bottom, 10) // Add some spacing below the hotkey section
            
            Divider()
            
            Text("ZapTicket remembers the projects you use most often to improve autocomplete suggestions. You can clear this memory at any time to reset the suggestions.")
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
            
            // NEW: Clear Suggestion Memory Button
            Button("Clear autocomplete memory") {
                @AppStorage("projectUsage") var projectUsageData: Data = Data()
                // Set the projectUsageData back to an empty Data object to clear it
                projectUsageData = Data()
                // Optionally, you might want to show some feedback to the user
                print("Project usage data cleared.")
            }
            .buttonStyle(.bordered) // Or .borderedProminent, depending on desired style
            .frame(maxWidth: .infinity, alignment: .center)
            
            Divider()
            
            VStack(alignment: .leading) {
                Text("How to Use").fontWeight(.semibold)
                // Update instructions to show the dynamic hotkey
                Text("1. Press **\(currentHotkeyString)** to open.")
                Text("2. Format: PROJECTKEY Task My Summary[: My description]")
                Text("3. Press **Tab** to autocomplete.")
                Text("4. Press **Enter** to create the ticket.")
            }
            .font(.footnote)
            
            Button("Quit App") {
                NSApplication.shared.terminate(nil)
            }
            .frame(maxWidth: .infinity, alignment: .center)
            
            Divider()
            
            // NEW: App Version Display
            VStack {
                Text("Thank you for using ZapTicket Version \(Bundle.main.appVersion) (\(Bundle.main.appBuild))")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.bottom, 5) // Add some padding below the version
            
        }
        .padding()
        .frame(width: 400)
        .onAppear {
            // Ensure the hotkey string is correctly displayed on initial appearance
            self.currentHotkeyString = hotkeyString(
                keyCode: UInt32(hotkeyCarbonKeyCode),
                modifiers: UInt32(hotkeyCarbonModifiers)
            )
            
            if let creds = KeychainService.shared.loadCredentials() {
                jiraEmail = creds.email
                jiraApiToken = creds.apiToken
                
                originalJiraEmail = creds.email
                originalJiraApiToken = creds.apiToken
            }
            
            selectedProjectKey = defaultProjectKey
        }
    }
}

private func hotkeyString(keyCode: UInt32, modifiers: UInt32) -> String {
    var components: [String] = []
    
    if (modifiers & UInt32(cmdKey)) != 0 { components.append("Cmd") }
    if (modifiers & UInt32(shiftKey)) != 0 { components.append("Shift") }
    if (modifiers & UInt32(optionKey)) != 0 { components.append("Option") }
    if (modifiers & UInt32(controlKey)) != 0 { components.append("Control") }
    
    var keyString: String?
    
    if let inputSource = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
       let layoutData = TISGetInputSourceProperty(inputSource, kTISPropertyUnicodeKeyLayoutData) {
        
        let data = unsafeBitCast(layoutData, to: CFData.self)
        let layout = unsafeBitCast(CFDataGetBytePtr(data), to: UnsafePointer<UCKeyboardLayout>.self)
        
        var deadKeyState: UInt32 = 0
        var chars: [UniChar] = [0]
        var actualLength: Int = 0
        
        let result = UCKeyTranslate(
            layout,
            UInt16(keyCode),
            UInt16(kUCKeyActionDisplay),
            0, // No modifier
            UInt32(LMGetKbdType()),
            OptionBits(kUCKeyTranslateNoDeadKeysBit),
            &deadKeyState,
            chars.count,
            &actualLength,
            &chars
        )
        
        if result == noErr {
            keyString = String(utf16CodeUnits: chars, count: actualLength).uppercased()
        }
    }
    
    // MODIFIED: Explicitly handle kVK_Space to show "Space"
    if keyCode == UInt32(kVK_Space) {
        components.append("Space")
    } else if let key = keyString, !key.isEmpty {
        components.append(key)
    } else {
        // Fallback for special keys
        switch keyCode {
        case UInt32(kVK_Space): components.append("Space")
        case UInt32(kVK_Return): components.append("Return")
        case UInt32(kVK_Delete): components.append("Delete")
        case UInt32(kVK_Escape): components.append("Escape")
        case UInt32(kVK_Tab): components.append("Tab")
        case UInt32(kVK_UpArrow): components.append("Up Arrow")
        case UInt32(kVK_DownArrow): components.append("Down Arrow")
        case UInt32(kVK_LeftArrow): components.append("Left Arrow")
        case UInt32(kVK_RightArrow): components.append("Right Arrow")
        default: components.append("Key \(keyCode)")
        }
    }
    
    return components.joined(separator: " + ")
}


// MARK: - Hotkey Recorder View
// This SwiftUI View is responsible for capturing the user's key presses
// when they are setting a new hotkey.
struct HotkeyRecorderView: NSViewRepresentable {
    @Binding var isRecording: Bool // Controls the visibility and active state of the recorder
    var onHotkeyRecorded: (UInt32, UInt32) -> Void // Callback for when a hotkey is captured
    
    func makeNSView(context: Context) -> NSHotkeyMonitorView {
        let view = NSHotkeyMonitorView()
        view.onEvent = { event in
            // Only process key down events
            if event.type == .keyDown {
                // Ignore standalone modifier key presses (e.g., just pressing Shift)
                // Key codes 55-60 typically correspond to modifier keys
                if event.keyCode >= 55 && event.keyCode <= 60 { return }
                
                // Convert NSEvent.ModifierFlags to Carbon modifier flags
                let carbonModifiers = getCarbonModifiers(from: event.modifierFlags)
                
                // Call the callback with the captured key code and modifiers
                onHotkeyRecorded(UInt32(event.keyCode), carbonModifiers)
                isRecording = false // Stop recording after a valid hotkey is pressed
            }
        }
        return view
    }
    
    func updateNSView(_ nsView: NSHotkeyMonitorView, context: Context) {
        // No updates needed after initial setup for this view
    }
    
    // Helper function to convert NSEvent.ModifierFlags to Carbon modifiers
    private func getCarbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var carbonFlags: UInt32 = 0
        if flags.contains(.command) { carbonFlags |= UInt32(cmdKey) }
        if flags.contains(.shift)   { carbonFlags |= UInt32(shiftKey) }
        if flags.contains(.option)  { carbonFlags |= UInt32(optionKey) }
        if flags.contains(.control) { carbonFlags |= UInt32(controlKey) }
        return carbonFlags
    }
}

// A custom NSView to capture global key events specifically for hotkey recording.
// It ensures that key presses are intercepted before other UI elements consume them.
class NSHotkeyMonitorView: NSView {
    var onEvent: ((NSEvent) -> Void)? // Closure to be called when a key event occurs
    
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            // Make this view the first responder to ensure it captures key events
            window?.makeFirstResponder(self)
        }
    }
    
    // Override keyDown to capture events
    override func keyDown(with event: NSEvent) {
        onEvent?(event) // Pass the event to the onEvent closure
        // DO NOT call super.keyDown(with: event) here.
        // Calling super would allow the event to propagate further, potentially
        // causing unintended input (e.g., typing into a text field behind the overlay).
    }
    
    // This property must return true for the view to accept first responder status
    override var acceptsFirstResponder: Bool { true }
}


// MARK: - ZapTicket View
struct ZapTicketView: View {
    @State private var inputText: String = ""
    @State private var feedbackMessage: String?
    @State private var feedbackType: FeedbackType = .info
    @State private var isLoading: Bool = false
    @FocusState private var isInputFocused: Bool
    
    // State for handling missing fields.
    @State private var missingField: JiraAPIService.MissingFieldInfo?
    @State private var missingFieldValue: String = "" // Used for text-only fields or to hold the final ID
    @State private var lastTicketData: JiraAPIService.TicketData?
    @FocusState private var isMissingFieldFocused: Bool
    @State private var collectedAdditionalFields: [String: Any] = [:]
    
    // State for autocomplete functionality.
    @State private var suggestion: String = ""
    @State private var projects: [JiraAPIService.JiraProject] = []
    @State private var issueTypes: [JiraAPIService.AllowedValue] = []
    @State private var projectIcon: NSImage?
    
    // ADDED: State for the new searchable picker
    @State private var missingFieldSearchText: String = ""
    @State private var filteredAllowedValues: [JiraAPIService.AllowedValue] = []
    @State private var highlightedIndex: Int = 0
    
    
    // MODIFIED: Jira email and API token now loaded from Keychain
    @State private var jiraEmail: String = ""
    @State private var jiraApiToken: String = ""
    
    @AppStorage("jiraDomain") private var jiraDomain: String = ""
    
    @Environment(\.colorScheme) var colorScheme
    
    @State private var isAnimatingBorder: Bool = false // New state variable for animation
    @State private var borderAnimationProgress: CGFloat = 0.0 // New state for progress
    
    @State private var isYellowAnimationActive: Bool = false
    @State private var yellowAnimationProgress: CGFloat = 0.0
    
    // Computed property for dynamic glow color
    private var currentGlowColor: Color {
        isLoading ? .blue : .yellow
    }
    
    var closeAction: () -> Void
    
    enum FeedbackType { case info, success, error }
    
    // NEW: State to control if the input should be a multiline TextEditor
    @State private var useMultilineInput: Bool = false
    @State private var didInputTypeChange: Bool = false
    
    var body: some View {
        VStack {
            if let field = missingField {
                missingFieldView(field: field)
            } else {
                mainInputView
            }
            
            if let message = feedbackMessage {
                Text(message)
                    .font(.caption)
                    .foregroundColor(feedbackColor)
                    .padding(.top, 4)
                    .transition(.opacity)
            }
        }
        .padding()
        
        // ADDED: Set a minimum height for the window content
        .frame(minWidth: 600)
                    
        .onReceive(NotificationCenter.default.publisher(for: .clearAndFocusInput)) { _ in
            self.resetInput()
            self.isInputFocused = true
            self.triggerYellowAnimation()
        }
        // NEW: Observe changes to Jira credentials from SettingsView
        .onReceive(NotificationCenter.default.publisher(for: .jiraCredentialsDidChange)) { _ in
            // Reload credentials from Keychain immediately when notified of a change
            if let credentials = KeychainService.shared.loadCredentials() {
                self.jiraEmail = credentials.email
                self.jiraApiToken = credentials.apiToken
            } else {
                self.jiraEmail = ""
                self.jiraApiToken = ""
            }
        }
        .onChange(of: isLoading) { newValue in
            if newValue { // If loading starts
                self.isAnimatingBorder = true
                self.borderAnimationProgress = 0.0 // <-- NEW: Reset progress to 0.0
                withAnimation(.linear(duration: 1.0).repeatForever(autoreverses: false)) {
                    self.borderAnimationProgress = 1.0 // Animate to 1.0 repeatedly
                }
            } else { // If loading stops
                // Stop the animation and reset state
                self.isAnimatingBorder = false
                // Immediately set progress to 0 without animation to "snap" it back for next time
                self.borderAnimationProgress = 0.0
            }
        }
        .onAppear {
            isInputFocused = true
            self.triggerYellowAnimation()
            
            // Load projects from cache immediately, then refresh in the background.
            self.projects = JiraAPIService.loadProjectsFromCache()
            
            if let credentials = KeychainService.shared.loadCredentials() {
                self.jiraEmail = credentials.email
                self.jiraApiToken = credentials.apiToken
            } else {
                self.jiraEmail = ""
                self.jiraApiToken = ""
            }
            
            
            JiraAPIService.getProjects(domain: jiraDomain, email: jiraEmail, apiToken: jiraApiToken) { result in
                if case .success(let fetchedProjects) = result {
                    self.projects = fetchedProjects
                    JiraAPIService.saveProjectsToCache(fetchedProjects)
                }
            }
        }
        .onChange(of: inputText) { newText in
            self.useMultilineInput = newText.count > 50 || newText.contains("\n")
        }
        .onChange(of: useMultilineInput) { newValue in
            // If we've just switched TO multiline input (newValue is true)
            if newValue { // If we've just switched TO multiline input
                if let firstColonIndex = inputText.firstIndex(of: ":") {
                    let prefix = inputText[...firstColonIndex] // Including the colon
                    var suffix = inputText[inputText.index(after: firstColonIndex)...]

                    // NEW: Trim leading spaces from the suffix
                    suffix = suffix.drop(while: { $0.isWhitespace })

                    // Insert a newline after the colon, with trimmed suffix
                    inputText = String(prefix) + "\n" + String(suffix)
                }
            }

            // Re-apply focus whenever useMultilineInput changes
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                self.isInputFocused = true
            }
            
        }
        .onChange(of: missingField) { newField in
            // Reset state when a new field prompt appears
            missingFieldSearchText = ""
            highlightedIndex = 0
            
            if let allowedValues = newField?.schema.allowedValues, !allowedValues.isEmpty {
                self.filteredAllowedValues = allowedValues
                // Delay ensures the view is ready before trying to focus.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    isMissingFieldFocused = true
                }
            } else if newField != nil {
                // It's a simple text field, not a picker
                self.filteredAllowedValues = []
                self.missingFieldValue = ""
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    isMissingFieldFocused = true
                }
            }
        }
        .background(
            Button("") {
                closeAction()
            }
                .keyboardShortcut(.escape, modifiers: [])
                .hidden()
        )
    }
    
    private func triggerYellowAnimation() {
        // Only run if not currently loading
        guard !isLoading else { return }

        yellowAnimationProgress = 0.0
        isYellowAnimationActive = true

        let sweepDuration: TimeInterval = 0.8 // Same duration as before

        withAnimation(.linear(duration: sweepDuration)) {
            yellowAnimationProgress = 1.0
        }
        
        // Schedule the fade-out after the sweep animation completes
        DispatchQueue.main.asyncAfter(deadline: .now() + sweepDuration) {
            withAnimation(.easeOut(duration: 0.3)) {
                isYellowAnimationActive = false
            }
            // Reset for next time
            yellowAnimationProgress = 0.0
        }
    }
    
    private var mainInputView: some View {
        HStack(spacing: 8) {
            Group {
                if let icon = projectIcon {
                    Image(nsImage: icon)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 24, height: 24)
                        .cornerRadius(4)
                } else {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 20))
                        .foregroundColor(isLoading ? .blue : .secondary) // Apply blue tint if loading, else secondary
                }
            }
            .foregroundColor(.secondary)
            .frame(width: 24, height: 24)
            
            
            ZStack(alignment: .leading) {
                // Placeholder and suggestion are always rendered behind the actual input
                if inputText.isEmpty && !useMultilineInput {
                    Text("PROJECT Ticket type Summary: Description")
                        .font(.system(size: 22))
                        .foregroundColor(colorScheme == .dark ? Color.white.opacity(0.5) : Color.black.opacity(0.5))
                        .padding(.leading, 1.5)
                        .allowsHitTesting(false)
                }
                
                Text(suggestion)
                    .font(.system(size: 22))
                    .foregroundColor(colorScheme == .dark ? Color.white.opacity(0.5) : Color.black.opacity(0.5))
                    .padding(.leading, 1.5)
                    .allowsHitTesting(false)
                
                // Conditional input field
                if useMultilineInput {
                    TransparentTextEditor(
                        text: $inputText,
                        font: .systemFont(ofSize: 22), // This is already correctly applied
                        textColor: NSColor.labelColor, // Added for clarity, as it's a default
                        onCommit: { handleSubmit(suppressFeedback: false) }, // <-- THIS WAS MISSING
                        onTab: { // <-- THIS WAS MISSING
                            if !suggestion.isEmpty {
                                inputText = suggestion + " "
                                suggestion = ""
                            }
                        }
                    )
                    .font(.system(size: 22))
                    .frame(minHeight: 100, maxHeight: 150) // Adjust height as needed for 5 lines
                    .focused($isInputFocused)
                    .background(Color.clear)
                    .padding(.vertical, 4) // Adjust padding for TextEditor
                    .onChange(of: inputText) { newValue in
                        // Ensure the onChange is handled for multiline as well
                        AutocompleteTextField.Coordinator(
                            AutocompleteTextField(
                            text: $inputText,
                            suggestion: $suggestion,
                            projects: $projects,
                            issueTypes: $issueTypes,
                            projectIcon: $projectIcon,
                            jiraEmail: jiraEmail,
                            jiraApiToken: jiraApiToken,
                            jiraDomain: jiraDomain,
                            onCommit: handleSubmit
                        )).controlTextDidChange(Notification(name: NSText.didChangeNotification, object: nil))
                    }
                    // Handle Tab and Enter key for TextEditor
                    .onExitCommand {
                        handleSubmit(suppressFeedback: false) // On Enter
                    }
                    .onTabCommand {
                        // If tab is pressed and there's a suggestion, complete it.
                        if !suggestion.isEmpty {
                            inputText = suggestion + " "
                            suggestion = ""
                        }
                    }
                } else {
                    AutocompleteTextField(
                        text: $inputText,
                        suggestion: $suggestion,
                        projects: $projects,
                        issueTypes: $issueTypes,
                        projectIcon: $projectIcon,
                        jiraEmail: jiraEmail,
                        jiraApiToken: jiraApiToken,
                        jiraDomain: jiraDomain,
                        onCommit: { suppressFeedback in
                            handleSubmit(suppressFeedback: suppressFeedback)
                        }
                    )
                    .focused($isInputFocused)
                }
            }
        }
        .padding()
        .background(Material.ultraThin)
        .cornerRadius(12)
        .shadow(radius: 6, x: 0, y: 5)
        .overlay(loadingOverlay)
        .overlay(
            Group {
                if isAnimatingBorder { // This is for the blue loading glow
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(
                            LinearGradient(
                                gradient: Gradient(colors: [
                                    .blue.opacity(0.0), // Always blue for loading
                                    .blue.opacity(0.8),
                                    .blue.opacity(0.0)
                                ]),
                                startPoint: UnitPoint(x: borderAnimationProgress * 1.5 - 0.5, y: borderAnimationProgress * 1.5 - 0.5),
                                endPoint: UnitPoint(x: borderAnimationProgress * 1.5 + 0.5, y: borderAnimationProgress * 1.5 + 0.5)
                            ),
                            lineWidth: 2
                        )
                        .opacity(isAnimatingBorder ? 1.0 : 0.0)
                        .animation(.linear(duration: 0.8), value: borderAnimationProgress)
                        .animation(.easeOut(duration: 0.3), value: isAnimatingBorder)
                }
            }
        )
        // NEW: YELLOW GLOW OVERLAY FOR BORDER (controlled by isYellowAnimationActive)
        .overlay(
            Group {
                if isYellowAnimationActive { // This is for the yellow initial glow
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(
                            LinearGradient(
                                gradient: Gradient(colors: [
                                    .yellow.opacity(0.0), // Always yellow for initial glow
                                    .yellow.opacity(0.8),
                                    .yellow.opacity(0.0)
                                ]),
                                startPoint: UnitPoint(x: yellowAnimationProgress * 1.5 - 0.5, y: yellowAnimationProgress * 1.5 - 0.5),
                                endPoint: UnitPoint(x: yellowAnimationProgress * 1.5 + 0.5, y: yellowAnimationProgress * 1.5 + 0.5)
                            ),
                            lineWidth: 2
                        )
                        .opacity(isYellowAnimationActive ? 1.0 : 0.0)
                        .animation(.linear(duration: 0.5), value: yellowAnimationProgress)
                        .animation(.easeOut(duration: 0.3), value: isYellowAnimationActive)
                }
            }
        )
    }
    
    @ViewBuilder
    private func missingFieldView(field: JiraAPIService.MissingFieldInfo) -> some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 12)
                .fill(Material.ultraThin)
                .shadow(radius: 10)

            VStack(alignment: .leading) {
                Text("Required Field: \(field.name)")
                    .font(.headline)
                    .padding([.top, .horizontal])

                if let allowedValues = field.schema.allowedValues, !allowedValues.isEmpty {
                    searchablePickerField(allowedValues: allowedValues)
                } else {
                    plainTextInputField(fieldName: field.name)
                }

                Spacer()
            }
            .overlay(loadingOverlay)
        }
        .overlay(
            Group {
                if isAnimatingBorder { // This is for the blue loading glow
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(
                            LinearGradient(
                                gradient: Gradient(colors: [
                                    .blue.opacity(0.0), // Always blue for loading
                                    .blue.opacity(0.8),
                                    .blue.opacity(0.0)
                                ]),
                                startPoint: UnitPoint(x: borderAnimationProgress * 1.5 - 0.5, y: borderAnimationProgress * 1.5 - 0.5),
                                endPoint: UnitPoint(x: borderAnimationProgress * 1.5 + 0.5, y: borderAnimationProgress * 1.5 + 0.5)
                            ),
                            lineWidth: 2
                        )
                        .opacity(isAnimatingBorder ? 1.0 : 0.0)
                        .animation(.linear(duration: 0.8), value: borderAnimationProgress)
                        .animation(.easeOut(duration: 0.3), value: isAnimatingBorder)
                }
            }
        )
    }
    
    @ViewBuilder
    private func searchablePickerField(allowedValues: [JiraAPIService.AllowedValue]) -> some View {
        HStack {
            Image(systemName: "magnifyingglass").foregroundColor(.secondary)
            SearchablePickerTextField(
                text: $missingFieldSearchText,
                onCommit: {
                    if highlightedIndex >= 0 && highlightedIndex < filteredAllowedValues.count {
                        selectAndSubmit(value: filteredAllowedValues[highlightedIndex])
                    }
                },
                onSelectNext: {
                    if !filteredAllowedValues.isEmpty {
                        highlightedIndex = (highlightedIndex + 1) % filteredAllowedValues.count
                    }
                },
                onSelectPrevious: {
                    if !filteredAllowedValues.isEmpty {
                        highlightedIndex = (highlightedIndex - 1 + filteredAllowedValues.count) % filteredAllowedValues.count
                    }
                }
            )
            .focused($isMissingFieldFocused)
            .onChange(of: missingFieldSearchText) { newValue in
                filteredAllowedValues = newValue.isEmpty
                    ? allowedValues
                    : allowedValues.filter {
                        $0.displayName.lowercased().contains(newValue.lowercased())
                    }
                highlightedIndex = 0
            }
        }
        .padding(8)
        .background(Color.black.opacity(0.1))
        .cornerRadius(8)
        .padding(.horizontal)
        .overlay(alignment: .topLeading) {
            if isMissingFieldFocused {
                allowedValuesDropdown()
            }
        }
    }
    
    
    @ViewBuilder
    private func allowedValuesDropdown() -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    if !filteredAllowedValues.isEmpty {
                        ForEach(Array(filteredAllowedValues.enumerated()), id: \.element.id) { index, value in
                            Button(action: { selectAndSubmit(value: value) }) {
                                Text(value.displayName)
                                    .padding(.vertical, 6)
                                    .padding(.horizontal, 8)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(highlightedIndex == index ? Color.accentColor.opacity(0.8) : Color.clear)
                                    .foregroundColor(highlightedIndex == index ? .white : .primary)
                                    .cornerRadius(6)
                            }
                            .buttonStyle(.plain)
                            .id(value.id)
                        }
                    } else {
                        Text("No results found")
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding()
                    }
                }
                .padding(2)
                .background(Material.regular)
                .cornerRadius(8)
                .shadow(radius: 5)
            }
            .frame(maxHeight: 250)
            .onChange(of: highlightedIndex) { newIndex in
                if newIndex >= 0 && newIndex < filteredAllowedValues.count {
                    let selectedId = filteredAllowedValues[newIndex].id
                    withAnimation(.easeOut(duration: 0.1)) {
                        proxy.scrollTo(selectedId, anchor: .center)
                    }
                }
            }
        }
        .padding(.top, 4)
        .offset(y: 45)
        .zIndex(1)
        .transition(.opacity.animation(.easeIn(duration: 0.1)))
    }
    
    @ViewBuilder
    private func plainTextInputField(fieldName: String) -> some View {
        HStack {
            Image(systemName: "pencil.and.ellipsis.rectangle").foregroundColor(.secondary)
            TextField("Enter value for \(fieldName)", text: $missingFieldValue, onCommit: handleRetrySubmit)
                .textFieldStyle(.plain)
                .font(.system(size: 22))
                .disabled(isLoading)
                .focused($isMissingFieldFocused)
        }
        .padding()
    }
    
    @ViewBuilder
    private var loadingOverlay: some View {
        if isLoading { ProgressView().scaleEffect(0.8).frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing) }
    }
    
    private var feedbackColor: Color {
        switch feedbackType {
        case .info:
            return .secondary
        case .success:
            return .green
        case .error:
            return .red
        }
    }
    
    private func handleSubmit(suppressFeedback: Bool? = nil) {
        // ADDED: Check if the input is a Jira issue key. If so, the action was already
        // handled (opened in browser), so we exit gracefully without showing an error.
        let issueKeyPattern = #"^([A-Z0-9]+-\d+)$"#
        if let range = inputText.range(of: issueKeyPattern, options: [.regularExpression, .caseInsensitive]),
           inputText[range].uppercased() == inputText.uppercased() {
            return
        }
        
        guard !inputText.isEmpty, let ticketData = JiraAPIService.parseInput(inputText) else {
            if (!(suppressFeedback ?? false)) {
                showFeedback("Invalid format. Use: PROJECT type summary", type: .error)
            }
            return
        }
        self.lastTicketData = ticketData
        self.collectedAdditionalFields = [:]
        submitTicket(data: ticketData, additionalFields: collectedAdditionalFields)
    }
    
    private func selectAndSubmit(value: JiraAPIService.AllowedValue) {
        self.missingFieldValue = value.id
        self.missingFieldSearchText = value.displayName
        handleRetrySubmit()
    }
    
    private func handleRetrySubmit() {
        guard let lastData = lastTicketData, let field = missingField, !missingFieldValue.isEmpty else { return }
        
        let value: Any
        
        // Determine the correct format based on the field's schema type and known Jira quirks.
        switch field.schema.type {
        case "string", "textarea":
            // Jira's 'environment' field often behaves like a rich-text field internally,
            // even if its schema type is reported as 'string' or 'textarea'.
            // Based on the error "Operation value must be an Atlassian Document",
            // we must send 'environment' as ADF.
            if field.id == "environment" {
                value = JiraAPIService.stringToAdf(text: missingFieldValue)
                print("DEBUG: handleRetrySubmit - Special case: Assigning 'environment' as ADF: \(missingFieldValue)")
            } else {
                // For other plain text fields (not environment), send as plain string.
                value = missingFieldValue
                print("DEBUG: handleRetrySubmit - Assigning field '\(field.id)' as plain string: \(missingFieldValue)")
            }
        case "richtext":
            // Explicitly convert rich text fields to ADF.
            value = JiraAPIService.stringToAdf(text: missingFieldValue)
            print("DEBUG: handleRetrySubmit - Assigning field '\(field.id)' as ADF (richtext schema): \(missingFieldValue)")
        case "array":
            // For multi-select fields (e.g., components, labels, multi-select custom fields).
            // Jira expects an array of objects, where each object contains an "id".
            value = [["id": missingFieldValue]]
            print("DEBUG: handleRetrySubmit - Assigning field '\(field.id)' as array of IDs: \(missingFieldValue)")
        default:
            // For other fields like 'option' (single-select), 'user', 'priority', etc.,
            // Jira typically expects an object with an "id" field.
            value = ["id": missingFieldValue]
            print("DEBUG: handleRetrySubmit - Assigning field '\(field.id)' as object with ID: \(missingFieldValue)")
        }
        
        collectedAdditionalFields[field.id] = value
        submitTicket(data: lastData, additionalFields: collectedAdditionalFields)
    }
    
    private func submitTicket(data: JiraAPIService.TicketData, additionalFields: [String: Any]?) {
        guard !isLoading, !jiraEmail.isEmpty, !jiraApiToken.isEmpty else {
            if jiraEmail.isEmpty || jiraApiToken.isEmpty {
                showFeedback("Please set your Jira Email and API Token in the menu bar settings.", type: .error)
            }
            return
        }
        
        isLoading = true
        
        JiraAPIService.createTicket(data: data, domain: jiraDomain, email: jiraEmail, apiToken: jiraApiToken, additionalFields: additionalFields) { result in
            isLoading = false
            switch result {
            case .success(let ticketInfo):
                NSWorkspace.shared.open(ticketInfo.url)
                
                TelemetryDeck.signal("app.action.ticket_created")
                //showFeedback("Successfully created ticket \(ticketInfo.key)!", type: .success)
                JiraAPIService.recordProjectUsage(projectKey: data.projectKey)
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { resetInput(); }
            case .failure(let error as JiraAPIService.JiraError):
                switch error {
                case .missingRequiredField(let info):
                    self.useMultilineInput = false
                    self.missingField = nil
                    DispatchQueue.main.async {
                        self.missingField = info
                    }
                    showFeedback("Please provide a value for the required field: \(info.name)", type: .info)
                default:
                    showFeedback("Error: \(error.localizedDescription)", type: .error)
                }
            case .failure(let error):
                showFeedback("Error: \(error.localizedDescription)", type: .error)
            }
        }
    }
    
    private func showFeedback(_ message: String, type: FeedbackType) {
        self.feedbackMessage = message; self.feedbackType = type
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { if self.feedbackMessage == message { self.feedbackMessage = nil } }
    }
    
    private func resetInput() {
        inputText = ""; missingField = nil; missingFieldValue = ""; lastTicketData = nil; collectedAdditionalFields = [:]; suggestion = ""; projectIcon = nil
        self.useMultilineInput = false // Reset multiline state on clear
        self.isInputFocused = true
    }
}

// NEW: Extension to handle TextEditor key commands
extension View {
    func onExitCommand(perform action: @escaping () -> Void) -> some View {
        self.modifier(ExitCommandModifier(action: action))
    }
    
    func onTabCommand(perform action: @escaping () -> Void) -> some View {
        self.modifier(TabCommandModifier(action: action))
    }
}

private struct ExitCommandModifier: ViewModifier {
    let action: () -> Void
    func body(content: Content) -> some View {
        content
            .background(
                Button("") {
                    action()
                }
                .keyboardShortcut(.return, modifiers: [])
                .hidden()
            )
    }
}

private struct TabCommandModifier: ViewModifier {
    let action: () -> Void
    func body(content: Content) -> some View {
        content
            .background(
                Button("") {
                    action()
                }
                .keyboardShortcut(.tab, modifiers: [])
                .hidden()
            )
    }
}

// MARK: - Autocomplete Text Field
struct AutocompleteTextField: NSViewRepresentable {
    @Binding var text: String // This is where 'text' is declared
    @Binding var suggestion: String
    @Binding var projects: [JiraAPIService.JiraProject]
    @Binding var issueTypes: [JiraAPIService.AllowedValue]
    @Binding var projectIcon: NSImage?

    
    struct UserProjectDefaults: Codable, Identifiable, Hashable {
        var id = UUID() // For Identifiable conformance
        let projectKey: String
        var usageCount: Int
    }
    
    var jiraEmail: String
    var jiraApiToken: String
    var jiraDomain: String

    var onCommit: (_ suppressFeedback: Bool?) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> CustomTextField {
        let textField = CustomTextField(frame: .zero)
        textField.delegate = context.coordinator
        textField.isBordered = false
        textField.backgroundColor = .clear
        textField.focusRingType = .none
        textField.font = .systemFont(ofSize: 22)
        textField.textColor = .labelColor
        return textField
    }

    func updateNSView(_ nsView: CustomTextField, context: Context) {
        // Ensure the NSTextField's stringValue is in sync with the SwiftUI binding.
        // This handles cases where 'text' is updated programmatically (e.g., from AppStorage).
        if nsView.stringValue != text { // 'text' here refers to the @Binding var text: String of the struct
            nsView.stringValue = text
        }
        context.coordinator.parent = self
    }

    class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: AutocompleteTextField
        private var previousText: String = ""

        init(_ parent: AutocompleteTextField) {
            self.parent = parent
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let textField = obj.object as? NSTextField else { return }
            var newText = textField.stringValue
            
            // If the user types a space when an auto complete suggestion
            // is active, trigger the auto complete
            if newText.hasSuffix(" ") && newText.count > previousText.count && !parent.suggestion.isEmpty {
                newText = parent.suggestion + " "
                textField.stringValue = newText
            }

            // If the user types a hyphen after a project autocomplete,
            // remove the intervening space for easy issue key entry.
            if newText.hasSuffix(" -") && newText.filter({ $0 == " " }).count < 2 {
                newText = String(newText.dropLast(2)) + "-"
                textField.stringValue = newText // Update the text field's value directly
            }
            
            // Update the parent's text binding with the (potentially modified) newText.
            // This is crucial for bidirectional synchronization.
            parent.text = newText
            
            self.previousText = newText // Update previous text for the next change
            
            updateSuggestion(for: parent.text)
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.insertTab(_:)) {
                if !parent.suggestion.isEmpty {
                    parent.text = parent.suggestion + " "
                    parent.suggestion = ""
                    updateSuggestion(for: parent.text)
                    return true
                }
                return false // Allow default tab behavior if no suggestion
            }
            
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                // Check if the input is a valid Jira issue key (e.g., "PROJ-123").
                let issueKeyPattern = #"^([A-Z0-9]+-\d+)$"#
                if let range = parent.text.range(of: issueKeyPattern, options: [.regularExpression, .caseInsensitive]),
                   parent.text[range].uppercased() == parent.text.uppercased() {

                    if let url = URL(string: "https://\(parent.jiraDomain)/browse/\(parent.text.uppercased())") {
                        NSWorkspace.shared.open(url)
                        DispatchQueue.main.async {
                            self.parent.onCommit(true)
                        }
                        
                        TelemetryDeck.signal("app.action.open_ticket")
                        return true
                    }
                }

                // Check for search query (e.g., "PROJECT ? my search query")
                if let questionMarkIndex = parent.text.firstIndex(of: "?") {
                    let projectKey = String(parent.text[..<questionMarkIndex]).trimmingCharacters(in: .whitespacesAndNewlines)
                    let searchQuery = String(parent.text[parent.text.index(after: questionMarkIndex)...]).trimmingCharacters(in: .whitespacesAndNewlines)

                    if !projectKey.isEmpty && !searchQuery.isEmpty {
                        let jqlQuery = "project = \"\(projectKey)\" AND text ~ \"\(searchQuery)\""
                        if let encodedJQL = jqlQuery.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
                           let url = URL(string: "https://\(parent.jiraDomain)/issues/?jql=\(encodedJQL)") {
                            NSWorkspace.shared.open(url)
                            DispatchQueue.main.async {
                                self.parent.onCommit(true)
                            }
                            
                            TelemetryDeck.signal("app.action.project_search")
                            return true
                        }
                    }
                }

                // If only the project key is entered (and no search query was detected), open the project page.
                let parts = parent.text.split(separator: " ", omittingEmptySubsequences: true)
                if parts.count == 1 && parent.suggestion.isEmpty {
                    let projectKey = String(parts[0])
                    if let url = URL(string: "https://\(parent.jiraDomain)/browse/\(projectKey)") {
                        NSWorkspace.shared.open(url)
                        DispatchQueue.main.async {
                            self.parent.onCommit(true)
                        }
                        TelemetryDeck.signal("app.action.open_project")
                        return true
                    }
                }

                // Fallback: If no special condition was met, proceed with the normal commit (ticket creation or missing fields).
                parent.onCommit(false)
                return true
            }

            return false
        }

        private func updateSuggestion(for text: String) {
            let parts = text.split(separator: " ", omittingEmptySubsequences: false)

            if parts.count == 1 {
                parent.projectIcon = nil
                parent.issueTypes = []
                let projectPart = String(parts[0]).uppercased()
                
                // Only update parent.text if it's different to avoid unnecessary UI updates
                if parent.text != projectPart {
                    parent.text = projectPart
                }

                guard !projectPart.isEmpty else {
                    parent.suggestion = ""
                    return
                }
                
                // NEW: Sort projects by usage
                @AppStorage("projectUsage") var projectUsageData: Data = Data()
                let decodedUsages = (try? JSONDecoder().decode([UserProjectDefaults].self, from: projectUsageData)) ?? []
                let sortedProjects = parent.projects.sorted { p1, p2 in
                    let usage1 = decodedUsages.first(where: { $0.projectKey == p1.key })?.usageCount ?? 0
                    let usage2 = decodedUsages.first(where: { $0.projectKey == p2.key })?.usageCount ?? 0

                    // Primary sort: higher usage count first
                    if usage1 != usage2 {
                        return usage1 > usage2
                    }
                    // Secondary sort: alphabetical by key for ties
                    return p1.key < p2.key
                }

                if let match = sortedProjects.first(where: { $0.key.starts(with: projectPart) && $0.key != projectPart }) {
                    parent.suggestion = match.key
                } else {
                    parent.suggestion = ""
                }
            } else if parts.count >= 2 {
                let projectKey = String(parts[0])

                let updateIssueTypeSuggestion = { (currentText: String) in
                    guard parts.count == 2 else {
                        self.parent.suggestion = ""
                        return
                    }
                    let issueTypePart = String(parts[1])
                    guard !issueTypePart.isEmpty else {
                        self.parent.suggestion = ""
                        return
                    }

                    if let match = self.parent.issueTypes.first(where: { $0.displayName.lowercased().hasPrefix(issueTypePart.lowercased()) }) {
                        let correctedPrefix = String(match.displayName.prefix(issueTypePart.count))
                        let correctedInput = "\(projectKey) \(correctedPrefix)"
                        let fullSuggestion = "\(projectKey) \(match.displayName)"

                        if self.parent.text != correctedInput {
                            self.parent.text = correctedInput
                        }

                        if fullSuggestion.lowercased() != correctedInput.lowercased() {
                            self.parent.suggestion = fullSuggestion
                        } else {
                            self.parent.suggestion = ""
                        }
                    } else {
                        self.parent.suggestion = ""
                    }
                }

                if parent.issueTypes.isEmpty && projectKey.count > 0 {
                    JiraAPIService.getIssueTypesForProject(projectKey: projectKey, domain: parent.jiraDomain, email: parent.jiraEmail, apiToken: parent.jiraApiToken) { result in
                        if case .success(let types) = result {
                            self.parent.issueTypes = types
                            updateIssueTypeSuggestion(text)
                        }
                    }
                } else {
                    updateIssueTypeSuggestion(text)
                }

                if parent.projectIcon == nil,
                   let project = parent.projects.first(where: { $0.key == projectKey }),
                   let urlString = project.avatarUrls?["48x48"],
                   let url = URL(string: urlString) {

                    ImageService.shared.loadImage(from: url, email: parent.jiraEmail, apiToken: parent.jiraApiToken) { image in
                        self.parent.projectIcon = image
                    }
                }

                if parts.count > 2 {
                    parent.suggestion = ""
                }

            } else {
                parent.suggestion = ""
                parent.projectIcon = nil
            }
        }
    }
}

// MARK: - Searchable Picker Text Field
struct SearchablePickerTextField: NSViewRepresentable {
    @Binding var text: String
    var onCommit: () -> Void
    var onSelectNext: () -> Void
    var onSelectPrevious: () -> Void
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    func makeNSView(context: Context) -> NSTextField {
        let textField = NSTextField(frame: .zero)
        textField.delegate = context.coordinator
        textField.isBordered = false
        textField.backgroundColor = .clear
        textField.focusRingType = .none
        textField.font = .systemFont(ofSize: 18)
        textField.textColor = .labelColor
        return textField
    }
    
    func updateNSView(_ nsView: NSTextField, context: Context) {
        nsView.stringValue = text
        context.coordinator.parent = self
    }
    
    class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: SearchablePickerTextField
        
        init(_ parent: SearchablePickerTextField) {
            self.parent = parent
        }
        
        func controlTextDidChange(_ obj: Notification) {
            guard let textField = obj.object as? NSTextField else { return }
            parent.text = textField.stringValue
        }
        
        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            switch commandSelector {
            case #selector(NSResponder.insertNewline(_:)):
                parent.onCommit()
                return true
            case #selector(NSResponder.moveUp(_:)):
                parent.onSelectPrevious()
                return true
            case #selector(NSResponder.moveDown(_:)):
                parent.onSelectNext()
                return true
            default:
                return false
            }
        }
    }
}

class CustomTextField: NSTextField {
    
}

class ImageService {
    static let shared = ImageService()
    private var imageCache = NSCache<NSURL, NSImage>()
    
    private init() {}
    
    func loadImage(from url: URL, email: String, apiToken: String, completion: @escaping (NSImage?) -> Void) {
        let nsURL = url as NSURL
        if let cachedImage = imageCache.object(forKey: nsURL) {
            completion(cachedImage)
            return
        }
        
        var request = URLRequest(url: url)
        let authString = "\(email):\(apiToken)"
        guard let authData = authString.data(using: .utf8) else {
            completion(nil)
            return
        }
        request.setValue("Basic \(authData.base64EncodedString())", forHTTPHeaderField: "Authorization")
        
        URLSession.shared.dataTask(with: request) { data, _, error in
            DispatchQueue.main.async {
                guard let data = data, error == nil, let image = NSImage(data: data) else {
                    completion(nil)
                    return
                }
                self.imageCache.setObject(image, forKey: nsURL)
                completion(image)
            }
        }.resume()
    }
}

// MARK: - Jira API Service
struct JiraAPIService {
    
    struct TicketData { let projectKey, issueType, summary, description: String }
    
    struct CreateMetaResponse: Decodable { let projects: [MetaProject] }
    struct MetaProject: Decodable { let issuetypes: [MetaIssueType] }
    struct MetaIssueType: Decodable { let fields: [String: MetaField]; let name: String; let id: String }
    struct MetaField: Decodable {
        let name: String
        let schema: MetaSchema
        let allowedValues: [AllowedValue]?
    }
    struct MetaSchema: Decodable, Hashable { let type: String }
    struct AllowedValue: Codable, Hashable, Identifiable {
        let id: String
        let name: String?
        let value: String?
        var displayName: String { value ?? name ?? "Unnamed Value" }
    }
    struct JiraProject: Identifiable, Codable {
        let id, key, name: String
        let archived: Bool?
        let avatarUrls: [String: String]?
        let issueTypes: [AllowedValue]?
    }
    
    struct MissingFieldInfo: Equatable, Hashable {
        let id, name: String
        struct Schema: Equatable, Hashable { let type: String; let allowedValues: [AllowedValue]? }
        let schema: Schema
    }
    
    enum JiraError: Error, LocalizedError {
        case missingRequiredField(info: MissingFieldInfo)
        case apiError(String)
        case underlying(Error)

        var errorDescription: String? {
            // Send telemetry here
            sendTelemetry(for: self)

            switch self {
            case .missingRequiredField(let info):
                return "The field '\(info.name)' is required."
            case .apiError(let message):
                return message
            case .underlying(let error):
                return error.localizedDescription
            }
        }

        private func sendTelemetry(for error: JiraError) {
            // Your telemetry logic here.
            // For example:
            var errorType: String = ""
            var errorParam: String = ""
            
            switch error {
                case .apiError(let message):
                    errorType = "apiError"
                    errorParam = message
                case .missingRequiredField:
                    errorType = "missingRequiredField"
                case .underlying(let underlyingError):
                    errorType = "underlying"
                    errorParam = underlyingError.localizedDescription
            }

            TelemetryDeck.signal("app.error." + errorType, parameters: [
                "errorDetails": errorParam
            ])
        }
    }
    
    struct JiraCreateResponse: Decodable { let key: String }
    struct JiraErrorResponse: Decodable { let errors: [String: String]? }
    
    private static let projectsCacheKey = "cachedJiraProjects"
    private static let issueTypesCacheKeyPrefix = "cachedIssueTypesForProject_"
    
    // NEW: AppStorage for project usage data
    @AppStorage("projectUsage") static var projectUsageData: Data = Data()
    
    static func saveProjectsToCache(_ projects: [JiraProject]) {
        if let data = try? JSONEncoder().encode(projects) {
            UserDefaults.standard.set(data, forKey: projectsCacheKey)
        }
    }
    
    static func loadProjectsFromCache() -> [JiraProject] {
        if let data = UserDefaults.standard.data(forKey: projectsCacheKey),
           let projects = try? JSONDecoder().decode([JiraProject].self, from: data) {
            return projects
        }
        return []
    }
    
    static func saveIssueTypesToCache(projectKey: String, issueTypes: [AllowedValue]) {
        if let data = try? JSONEncoder().encode(issueTypes) {
            UserDefaults.standard.set(data, forKey: "\(issueTypesCacheKeyPrefix)\(projectKey)")
        }
    }
    
    static func loadIssueTypesFromCache(projectKey: String) -> [AllowedValue] {
        if let data = UserDefaults.standard.data(forKey: "\(issueTypesCacheKeyPrefix)\(projectKey)"),
           let issueTypes = try? JSONDecoder().decode([AllowedValue].self, from: data) {
            return issueTypes
        }
        return []
    }
    
    static func parseInput(_ text: String) -> TicketData? {
        let pattern = #"^(\S+)\s+(\S+)\s+(.*)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .dotMatchesLineSeparators) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range) else { return nil }
        
        guard
            let projectRange = Range(match.range(at: 1), in: text),
            let typeRange = Range(match.range(at: 2), in: text),
            let restRange = Range(match.range(at: 3), in: text)
        else {
            return nil
        }
        
        let projectKey = String(text[projectRange])
        let issueType = String(text[typeRange])
        let restOfString = String(text[restRange])
        
        var summary: String
        var description: String
        
        if let colonIndex = restOfString.firstIndex(of: ":") {
            summary = String(restOfString[..<colonIndex]).trimmingCharacters(in: .whitespaces)
            description = String(restOfString[restOfString.index(after: colonIndex)...]).trimmingCharacters(in: .whitespaces)
        } else {
            summary = restOfString.trimmingCharacters(in: .whitespaces)
            description = ""
        }
        
        guard !summary.isEmpty else {
            return nil
        }
        
        return TicketData(
            projectKey: projectKey,
            issueType: issueType,
            summary: summary,
            description: description
        )
    }
    
    // NEW: Struct to hold project usage data
    struct UserProjectDefaults: Codable, Identifiable, Hashable {
        var id = UUID() // For Identifiable conformance
        let projectKey: String
        var usageCount: Int
    }

    static func recordProjectUsage(projectKey: String) {
        var usages = (try? JSONDecoder().decode([UserProjectDefaults].self, from: projectUsageData)) ?? []

        if let index = usages.firstIndex(where: { $0.projectKey == projectKey }) {
            usages[index].usageCount += 1
        } else {
            usages.append(UserProjectDefaults(projectKey: projectKey, usageCount: 1))
        }

        if let encoded = try? JSONEncoder().encode(usages) {
            projectUsageData = encoded
        }
    }
    
    static func getProjects(domain: String, email: String, apiToken: String, completion: @escaping (Result<[JiraProject], Error>) -> Void) {
        guard let url = URL(string: "https://\(domain)/rest/api/3/project") else {
            completion(.failure(JiraError.apiError("Invalid Project URL"))); return
        }
        var request = URLRequest(url: url)
        let authString = "\(email):\(apiToken)"; guard let authData = authString.data(using: .utf8) else { return }
        request.setValue("Basic \(authData.base64EncodedString())", forHTTPHeaderField: "Authorization")
        
        URLSession.shared.dataTask(with: request) { data, _, error in
            DispatchQueue.main.async {
                if let error = error { completion(.failure(error)); return }
                guard let data = data, let projects = try? JSONDecoder().decode([JiraProject].self, from: data) else {
                    completion(.failure(JiraError.apiError("Could not parse Jira projects."))); return
                }
                let activeProjects = projects.filter { !($0.archived ?? false) }

                completion(.success(activeProjects))
            }
        }.resume()
    }
    
    static func getIssueTypesForProject(projectKey: String, domain: String, email: String, apiToken: String, completion: @escaping (Result<[AllowedValue], Error>) -> Void) {
        let cachedTypes = loadIssueTypesFromCache(projectKey: projectKey)
        if !cachedTypes.isEmpty {
            completion(.success(cachedTypes))
        }
        
        guard let url = URL(string: "https://\(domain)/rest/api/3/project/\(projectKey)") else {
            if cachedTypes.isEmpty { completion(.failure(JiraError.apiError("Invalid Issue Type URL for project"))) }
            return
        }
        var request = URLRequest(url: url)
        let authString = "\(email):\(apiToken)"; guard let authData = authString.data(using: .utf8) else { return }
        request.setValue("Basic \(authData.base64EncodedString())", forHTTPHeaderField: "Authorization")
        
        URLSession.shared.dataTask(with: request) { data, _, error in
            DispatchQueue.main.async {
                if let error = error { if cachedTypes.isEmpty { completion(.failure(error)) }; return }
                guard let data = data else {
                    if cachedTypes.isEmpty { completion(.failure(JiraError.apiError("No data from project details endpoint."))) }
                    return
                }
                
                if let projectDetails = try? JSONDecoder().decode(JiraProject.self, from: data),
                   let issueTypes = projectDetails.issueTypes {
                    saveIssueTypesToCache(projectKey: projectKey, issueTypes: issueTypes)
                    completion(.success(issueTypes))
                } else {
                    if cachedTypes.isEmpty { completion(.failure(JiraError.apiError("Could not parse issue types from project details."))) }
                }
            }
        }.resume()
    }
    
    private static func getFieldMetadata(data: TicketData, domain: String, email: String, apiToken: String, completion: @escaping (Result<[String: MetaField], Error>) -> Void) {
        guard let url = URL(string: "https://\(domain)/rest/api/3/issue/createmeta?projectKeys=\(data.projectKey)&issuetypeNames=\(data.issueType)&expand=projects.issuetypes.fields") else {
            completion(.failure(JiraError.apiError("Invalid Metadata URL"))); return
        }
        var request = URLRequest(url: url)
        let authString = "\(email):\(apiToken)"; guard let authData = authString.data(using: .utf8) else { return }
        request.setValue("Basic \(authData.base64EncodedString())", forHTTPHeaderField: "Authorization")
        
        URLSession.shared.dataTask(with: request) { data, _, error in
            DispatchQueue.main.async {
                if let error = error { completion(.failure(error)); return }
                guard let data = data else {
                    completion(.failure(JiraError.apiError("No data received from metadata endpoint."))); return
                }
                
                do {
                    let metaResponse = try JSONDecoder().decode(CreateMetaResponse.self, from: data)
                    if let fields = metaResponse.projects.first?.issuetypes.first?.fields {
                        completion(.success(fields))
                    } else {
                        let errorMessage = "Could not find fields in the parsed metadata. The project or issue type might be wrong."
                        if let jsonString = String(data: data, encoding: .utf8) { print(jsonString) }
                        completion(.failure(JiraError.apiError(errorMessage)))
                    }
                } catch {
                    var errorMessage = "Could not parse Jira field metadata. Error: \(error.localizedDescription)."
                    if String(data: data, encoding: .utf8) != nil {
                        errorMessage += " See Xcode console for the full JSON response that failed to parse."
                    }
                    if let decodingError = error as? DecodingError { errorMessage += "\nDecoding Error Details: \(decodingError)" }
                    completion(.failure(JiraError.apiError(errorMessage)))
                }
            }
        }.resume()
    }
    
    static func createTicket(data: TicketData, domain: String, email: String, apiToken: String, additionalFields: [String: Any]?, completion: @escaping (Result<(key: String, url: URL), Error>) -> Void) {
        guard let url = URL(string: "https://\(domain)/rest/api/3/issue") else {
            completion(.failure(JiraError.apiError("Invalid Jira Domain"))); return
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"; request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let authString = "\(email):\(apiToken)"; guard let authData = authString.data(using: .utf8) else { return }
        request.setValue("Basic \(authData.base64EncodedString())", forHTTPHeaderField: "Authorization")
        
        var fields: [String: Any] = [
            "project": ["key": data.projectKey.uppercased()],
            "summary": data.summary,
            "issuetype": ["name": data.issueType]
        ]
        
        // Ensure description is always in ADF format if present
        if !data.description.isEmpty {
            fields["description"] = stringToAdf(text: data.description)
        }
        
        // Process additionalFields: assume they are already in the correct format (string, object, or ADF)
        additionalFields?.forEach { (key, value) in
            // Directly assign the value. `handleRetrySubmit` is now responsible for ADF conversion.
            fields[key] = value
            print("DEBUG: createTicket - Adding field '\(key)' with value (assumed pre-formatted): \(value)")
        }
        
        // ADDED DEBUG LOG: Log the full JSON payload before sending
        guard let httpBody = try? JSONSerialization.data(withJSONObject: ["fields": fields], options: [.prettyPrinted, .sortedKeys]) else { // Added .sortedKeys for consistent logging
            print("ERROR: Failed to serialize JSON body for ticket creation.")
            completion(.failure(JiraError.apiError("Failed to serialize JSON body"))); return
        }
        if let jsonString = String(data: httpBody, encoding: .utf8) {
            print("DEBUG: Request Body for Jira Ticket Creation:\n\(jsonString)")
        }
        request.httpBody = httpBody
        
        URLSession.shared.dataTask(with: request) { responseData, response, error in
            DispatchQueue.main.async {
                if let error = error {
                    print("ERROR: Network request failed: \(error.localizedDescription)")
                    completion(.failure(JiraError.underlying(error))); return
                }
                guard let httpResponse = response as? HTTPURLResponse, let responseData = responseData else {
                    print("ERROR: Invalid response from server (no HTTPURLResponse or responseData).")
                    completion(.failure(JiraError.apiError("Invalid response from server"))); return
                }
                
                // ADDED DEBUG LOG: Log HTTP status code
                print("DEBUG: HTTP Status Code: \(httpResponse.statusCode)")
                
                if (200...299).contains(httpResponse.statusCode) {
                    if let jiraResponse = try? JSONDecoder().decode(JiraCreateResponse.self, from: responseData),
                       let ticketURL = URL(string: "https://\(domain)/browse/\(jiraResponse.key)") {
                        print("DEBUG: Successfully created ticket: \(jiraResponse.key)")
                        completion(.success((key: jiraResponse.key, url: ticketURL)))
                    } else {
                        // ADDED DEBUG LOG: Log raw response data if decoding fails
                        if let responseBody = String(data: responseData, encoding: .utf8) {
                            print("ERROR: Failed to decode success response. Raw data:\n\(responseBody)")
                        }
                        completion(.failure(JiraError.apiError("Failed to decode success response.")))
                    }
                } else {
                    // ADDED DEBUG LOG: Log raw error response data
                    if let responseBody = String(data: responseData, encoding: .utf8) {
                        print("ERROR: Jira API Error Response (\(httpResponse.statusCode)):\n\(responseBody)")
                    }
                    
                    if let errorResponse = try? JSONDecoder().decode(JiraErrorResponse.self, from: responseData),
                       let errors = errorResponse.errors, let firstError = errors.first,
                       firstError.value.lowercased().contains("is required") {
                        
                        print("DEBUG: Detected missing required field: '\(firstError.key)' - '\(firstError.value)'")
                        
                        getFieldMetadata(data: data, domain: domain, email: email, apiToken: apiToken) { metaResult in
                            switch metaResult {
                            case .success(let metaFields):
                                if let fieldInfo = metaFields[firstError.key] {
                                    let allowedValues = fieldInfo.allowedValues
                                    let schema = MissingFieldInfo.Schema(type: fieldInfo.schema.type, allowedValues: allowedValues)
                                    let missingInfo = MissingFieldInfo(id: firstError.key, name: fieldInfo.name, schema: schema)
                                    print("DEBUG: Resolved missing field metadata: ID=\(firstError.key), Name=\(fieldInfo.name), Type=\(fieldInfo.schema.type)")
                                    completion(.failure(JiraError.missingRequiredField(info: missingInfo)))
                                } else {
                                    print("ERROR: Jira said field '\(firstError.key)' is required, but it was not found in metadata.")
                                    completion(.failure(JiraError.apiError("Jira said field '\(firstError.key)' is required, but it was not found in metadata.")))
                                }
                            case .failure(let metaError):
                                print("ERROR: Failed to get field metadata: \(metaError.localizedDescription)")
                                completion(.failure(metaError))
                            }
                        }
                    } else if let responseBody = String(data: responseData, encoding: .utf8) {
                        print("ERROR: Jira API Error (\(httpResponse.statusCode)): \(responseBody)")
                        completion(.failure(JiraError.apiError("Error \(httpResponse.statusCode): \(responseBody)")))
                    } else {
                        print("ERROR: An unknown API error occurred (\(httpResponse.statusCode)) with no decodable body.")
                        completion(.failure(JiraError.apiError("An unknown API error occurred (\(httpResponse.statusCode)).")))
                    }
                }
            }
        }.resume()
    }
    
    // Helper function to convert a string to ADF format
    static func stringToAdf(text: String) -> [String: Any] {
        return [
            "type": "doc",
            "version": 1,
            "content": [[
                "type": "paragraph",
                "content": [[
                    "type": "text",
                    "text": text
                ]]
            ]]
        ]
    }
}
