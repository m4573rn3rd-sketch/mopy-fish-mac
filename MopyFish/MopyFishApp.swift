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
                .frame(minWidth: 780, minHeight: 500)
        }
        .defaultSize(width: 880, height: 600)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About \(MopyMetadata.appName)") {
                    let credits = NSMutableAttributedString(
                        string: "macOS Swift & Metal Virtual Pet by \(MopyMetadata.developerName)\nEmail: \(MopyMetadata.developerEmail)\n\(MopyMetadata.repositoryURL)\n\nBuilt natively in SwiftUI & Apple Metal using 662 GIMP-enhanced Parrot Fish frames, REALsync bridge routing, Aquarium Store, and Tamagotchi virtual pet care.",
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

            CommandMenu("Pet Care") {
                Button("Feed Fish") {
                    brain.feedRegular()
                }
                .keyboardShortcut("f", modifiers: .command)

                Button("Play with Fish") {
                    brain.playWithFish()
                }
                .keyboardShortcut("p", modifiers: .command)

                Button(brain.state.isSleeping ? "Wake Fish" : "Sleep / Nap Time") {
                    brain.toggleSleep()
                }
                .keyboardShortcut("l", modifiers: .command)

                Button("Advance +1 Hour") {
                    brain.advanceOneHour()
                }
                .keyboardShortcut("h", modifiers: .command)

                Divider()

                Button("Open Aquarium Store") {
                    NotificationCenter.default.post(name: .mopyOpenStore, object: nil)
                }
                .keyboardShortcut("b", modifiers: .command)

                Button("Fish Colors & Tankmates") {
                    NotificationCenter.default.post(name: .mopyOpenPets, object: nil)
                }
                .keyboardShortcut("t", modifiers: .command)

                Button("Toggle 4K Photo / 4K 3D Mode") {
                    brain.toggleRenderMode()
                }
                .keyboardShortcut("3", modifiers: .command)

                Divider()

                Button("Toggle Bubble Sound") {
                    brain.toggleSound()
                }
                .keyboardShortcut("m", modifiers: .command)
            }
        }
    }
}
