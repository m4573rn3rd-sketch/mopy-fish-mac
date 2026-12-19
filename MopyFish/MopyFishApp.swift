import AppKit
import SwiftUI

@main
struct MopyFishApp: App {
    @StateObject private var brain = MopyFishBrain()

    init() {
        DispatchQueue.main.async {
            if let icon = NSImage(named: "AppIcon") {
                NSApplication.shared.applicationIconImage = icon
            } else if let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
                      let icon = NSImage(contentsOf: url) {
                NSApplication.shared.applicationIconImage = icon
            }
        }
    }

    var body: some Scene {
        WindowGroup("MOPy Fish") {
            AquariumView(brain: brain)
                .frame(minWidth: 560, minHeight: 440)
        }
        .defaultSize(width: 680, height: 540)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About \(MopyMetadata.appName)") {
                    let credits = NSMutableAttributedString(
                        string: "macOS Swift Rebuild by \(MopyMetadata.developerName)\nEmail: \(MopyMetadata.developerEmail)\n\(MopyMetadata.repositoryURL)\n\nBuilt natively in SwiftUI using the original 662 photographed Parrot Fish frames and REALsync state graph.",
                        attributes: [
                            .font: NSFont.systemFont(ofSize: 11),
                            .foregroundColor: NSColor.secondaryLabelColor
                        ]
                    )
                    NSApplication.shared.orderFrontStandardAboutPanel(options: [
                        .applicationName: MopyMetadata.appName,
                        .applicationVersion: MopyMetadata.version,
                        .credits: credits,
                        .init(rawValue: "Copyright"): MopyMetadata.copyright
                    ])
                }
            }

            CommandGroup(after: .newItem) {
                Button("Feed Fish") {
                    brain.feedRegular()
                }
                .keyboardShortcut("f", modifiers: .command)

                Button("Toggle Bubble Sound") {
                    brain.toggleSound()
                }
                .keyboardShortcut("m", modifiers: .command)
            }
        }
    }
}
