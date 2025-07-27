//
//  SettingsView.swift
//  ZapTicket
//
//  Created by Nik on 2025-07-20.
//

import SwiftUI
import Carbon


// MARK: - Settings View (for Menu Bar)
struct SettingsView: View {
    // MODIFIED: Jira email and API token now stored in Keychain.
    @State private var jiraEmail: String = ""
    @State private var jiraApiToken: String = ""
    @State private var originalJiraEmail: String = ""
    @State private var originalJiraApiToken: String = ""
    @State private var selectedProjectKey: String = ""
    @State private var checkmarkTrimEnd: CGFloat = 0.0

    
    @AppStorage("jiraDomain") private var jiraDomain: String = ""
    @AppStorage("defaultProjectKey") var defaultProjectKey: String = ""
    
    // ADDED: Hotkey storage properties
    @AppStorage("hotkeyCarbonKeyCode") private var hotkeyCarbonKeyCode: Int = Int(kVK_Space)
    @AppStorage("hotkeyCarbonModifiers") private var hotkeyCarbonModifiers: Int = Int(cmdKey | shiftKey)
    
    @State private var isRecordingHotkey: Bool = false
    @State private var currentHotkeyString: String = "Cmd + Shift + Space" // Initial display
    
    @State private var showPopover = false
    
    struct CheckmarkShape: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            // Define the path for your checkmark here
            // Example points for a simple checkmark:
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.midX * 0.7, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            return path
        }
    }
    
    func saveCredentials() {
        let creds = Credentials(email: jiraEmail, apiToken: jiraApiToken)
        KeychainService.shared.save(credentials: creds)
        NotificationCenter.default.post(name: .jiraCredentialsDidChange, object: nil)
        
        jiraEmail = creds.email
        jiraApiToken = creds.apiToken
        
        originalJiraEmail = creds.email
        originalJiraApiToken = creds.apiToken
    }
    
    func loadCredentials() {
        if !jiraEmail.isEmpty {
            return
        }
        
        if let creds = KeychainService.shared.loadCredentials() {
            jiraEmail = creds.email
            jiraApiToken = creds.apiToken
            
            originalJiraEmail = creds.email
            originalJiraApiToken = creds.apiToken
        }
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
                    // Display the current hotkey combination
                    HotkeyDisplayView(hotkeyString: currentHotkeyString)
                    
                    Spacer()
                    
                    Button(action: {
                        isRecordingHotkey.toggle()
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
                    //.background(Color.black.opacity(0.3).ignoresSafeArea()) // Dim background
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
            
            VStack {
                HStack() {
                    Button("Clear autocomplete memory") {
                        @AppStorage("projectUsage") var projectUsageData: Data = Data()
                        // Set the projectUsageData back to an empty Data object to clear it
                        projectUsageData = Data()
                        // Optionally, you might want to show some feedback to the user
                        print("Project usage data cleared.")

                        checkmarkTrimEnd = 0.0 // Reset before animating
                        withAnimation(.easeOut(duration: 0.5)) {
                            checkmarkTrimEnd = 1.0 // Animate the drawing
                        }
                        
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8 + 0.5) { // 1.3 seconds total delay
                                checkmarkTrimEnd = 0.0 // Reset the trim to "undraw" the checkmark
                            }
                    }
                    .padding(.leading, 10)
                    
                    Button(action: {
                        showPopover.toggle()
                    }) {
                        Image(systemName: "questionmark.circle")
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain) // Prevents default button styling
                    .popover(isPresented: $showPopover, arrowEdge: .bottom) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("ZapTicket remembers the projects you use most often to improve autocomplete suggestions. You can clear this memory at any time to reset the suggestions.")
                                .font(.body)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding()
                        .frame(width: 300)
                    }
                    
                    CheckmarkShape()
                        .trim(from: 0, to: checkmarkTrimEnd)
                        .stroke(Color.green, lineWidth: 2)
                        .frame(width: 10, height: 10) // Adjust size as needed
                        .opacity(checkmarkTrimEnd > 0 ? 1 : 0) // Hide when not animating
                }
                .alignmentGuide(.firstTextBaseline) { d in d[VerticalAlignment.center] } // optional tweak
                .frame(maxWidth: .infinity, alignment: .center)
            }
            .frame(maxWidth: .infinity)
            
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
            
            loadCredentials()
            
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


// MARK: - HotkeyDisplayView
struct HotkeyDisplayView: View {
    let hotkeyString: String

    var body: some View {
        HStack(spacing: 5) { // Reduced spacing to make the + signs look better
            // Split the hotkey string by " + " to get individual components
            let components = hotkeyString.components(separatedBy: " + ")

            ForEach(components, id: \.self) { component in
                if component != components.first {
                    // Add a plus sign between components, but not before the first one
                    Text("+")
                        .font(.system(size: 16, weight: .bold)) // Make the plus sign bolder
                        .foregroundColor(.secondary)
                }

                HotkeyButton(label: component)
            }
        }
    }
}

// MARK: - HotkeyButton (Helper View)
struct HotkeyButton: View {
    let label: String

    var body: some View {
        Group {
            switch label {
            case "Cmd":
                Image(systemName: "command")
                    .font(.system(size: 14, weight: .semibold))
            case "Shift":
                Image(systemName: "shift")
                    .font(.system(size: 14, weight: .semibold))
            case "Option":
                Image(systemName: "option")
                    .font(.system(size: 14, weight: .semibold))
            case "Control":
                Image(systemName: "control")
                    .font(.system(size: 14, weight: .semibold))
            case "Space": // For the space key, you might just want text or a custom icon
                Text("Space")
                    .font(.system(size: 14, weight: .semibold))
            default:
                // For other keys (e.g., 'A', '1', '3'), display the text
                Text(label)
                    .font(.system(size: 14, weight: .semibold))
            }
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 8)
        .background(Material.ultraThin)
        .cornerRadius(6) // Slightly increased corner radius for a softer look
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(Color.gray.opacity(0.3), lineWidth: 1) // Add a subtle border
        )
    }
}
