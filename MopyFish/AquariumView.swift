import AppKit
import SwiftUI

struct AquariumView: View {
    @ObservedObject var brain: MopyFishBrain
    @State private var showManual = false
    @State private var showSettings = false

    var body: some View {
        VStack(spacing: 0) {
            topStatusBar
            aquariumCanvas
            Divider()
            bottomControlBar
        }
        .background(Color.black)
        .sheet(isPresented: $showManual) {
            ManualSheetView(sections: brain.manualSections)
        }
        .sheet(isPresented: $showSettings) {
            FishSettingsSheet(brain: brain)
        }
    }

    private var topStatusBar: some View {
        HStack(spacing: 14) {
            HStack(spacing: 6) {
                Image(systemName: brain.mood.symbolName)
                    .foregroundStyle(brain.mood.tint)
                Text(brain.state.fishName)
                    .font(.headline)
                Text("• \(brain.mood.rawValue)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            HStack(spacing: 12) {
                Label("\(brain.state.points) pts", systemImage: "shippingbox.fill")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.yellow)
                    .help("MOPy Points — unlock Plant (800), Bubbles (1600), Thermometer (2400), Heart Food (3200)")

                if brain.hasThermometer {
                    Label(String(format: "%.0f°F", brain.state.temperatureF), systemImage: "thermometer.medium")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(tempColor)
                }

                MeterPill(label: "Food", value: brain.state.hunger, color: .orange)
                MeterPill(label: "Mood", value: brain.state.happiness, color: .pink)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
    }

    private var tempColor: Color {
        if brain.state.temperatureF < 70 { return .cyan }
        if brain.state.temperatureF > 75 { return .red }
        return .green
    }

    private var aquariumCanvas: some View {
        ZStack {
            // Custom 60 FPS Apple Metal GPU Aquarium Renderer
            MetalAquariumView(brain: brain)

            // Subtle Metal GPU badge in top-right corner
            VStack {
                HStack {
                    Spacer()
                    Label("Metal • \(brain.gpuName)", systemImage: "gpu")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.55))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.black.opacity(0.35))
                        .clipShape(Capsule())
                        .padding(10)
                }
                Spacer()
                Text(brain.statusBanner)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.80))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.45))
                    .clipShape(Capsule())
                    .padding(.bottom, 10)
            }
            .allowsHitTesting(false)
        }
    }

    private var bottomControlBar: some View {
        HStack(spacing: 10) {
            Button {
                brain.feedRegular()
            } label: {
                Label("Feed", systemImage: "takeoutbag.and.cup.and.straw.fill")
            }
            .help("Drop regular fish food (⌘F)")

            Button {
                brain.feedHeartFood()
            } label: {
                Label("Heart Food", systemImage: "heart.circle.fill")
            }
            .disabled(!brain.hasHeartFood)
            .help(brain.hasHeartFood ? "Give special heart food!" : "Unlocks at 3200 MOPy points")

            Divider().frame(height: 18)

            if brain.hasThermometer {
                HStack(spacing: 4) {
                    Button {
                        brain.adjustTemperature(delta: -1)
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    .help("Cool water (-1°F)")

                    Text("Heater")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Button {
                        brain.adjustTemperature(delta: 1)
                    } label: {
                        Image(systemName: "plus.circle")
                    }
                    .help("Warm water (+1°F)")
                }
                Divider().frame(height: 18)
            }

            Button {
                brain.earnMopyPoints(200)
            } label: {
                Label("+200 MOPy", systemImage: "printer.fill")
            }
            .help("Simulate HP MOPy printing reward (+200 points)")

            Spacer()

            Button {
                brain.toggleSound()
            } label: {
                Image(systemName: brain.state.soundEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
            }
            .help("Toggle aquarium bubble sound (⌘M)")

            Button {
                showManual = true
            } label: {
                Image(systemName: "info.circle")
            }
            .help("Original 1997 MOPy Fish Guide (⌘I)")

            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape")
            }
            .help("Name fish, unlock accessories, or revive")
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.bar)
    }
}

private struct MeterPill: View {
    let label: String
    let value: Double
    let color: Color

    var body: some View {
        HStack(spacing: 5) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            ProgressView(value: max(0, min(1, value)))
                .tint(color)
                .frame(width: 44)
        }
    }
}

private struct FishSettingsSheet: View {
    @ObservedObject var brain: MopyFishBrain
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("MOPy Fish Settings")
                .font(.title3.weight(.semibold))

            Form {
                TextField("Fish Name:", text: $brain.state.fishName)

                Toggle("Unlock All Tank Accessories", isOn: Binding(
                    get: { brain.state.unlockAllAccessories },
                    set: { brain.toggleUnlockAll($0) }
                ))

                HStack(spacing: 10) {
                    AccessoryPill(name: "Plant", unlocked: brain.hasPlant)
                    AccessoryPill(name: "Bubbles", unlocked: brain.hasBubbles)
                    AccessoryPill(name: "Thermo", unlocked: brain.hasThermometer)
                    AccessoryPill(name: "Hearts", unlocked: brain.hasHeartFood)
                }

                Toggle("Metal Water Caustics & Particles", isOn: Binding(
                    get: { brain.state.metalCausticsEnabled },
                    set: { brain.toggleMetalCaustics($0) }
                ))

                Toggle("Aquarium Bubble Sound", isOn: Binding(
                    get: { brain.state.soundEnabled },
                    set: { _ in brain.toggleSound() }
                ))

                LabeledContent("MOPy Points", value: "\(brain.state.points)")
                LabeledContent("Active REALsync Clip", value: "\(brain.currentClipName) (frame #\(brain.currentFrameNumber))")
            }
            .formStyle(.grouped)

            HStack {
                Button("Bring Fish to Life") {
                    brain.bringFishToLife()
                }
                Spacer()
                Button("Done") {
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 460, height: 375)
    }
}

private struct AccessoryPill: View {
    let name: String
    let unlocked: Bool

    var body: some View {
        Label(name, systemImage: unlocked ? "checkmark.circle.fill" : "lock.fill")
            .font(.caption2)
            .foregroundStyle(unlocked ? .green : .secondary)
    }
}

private struct ManualSheetView: View {
    let sections: [MopyManualParser.Section]
    @State private var selectedID: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("MOPy Fish — Original 1997 Guide")
                    .font(.headline)
                Spacer()
                Button("Close") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(14)
            Divider()

            HSplitView {
                List(sections, selection: $selectedID) { sec in
                    Text(sec.title).tag(sec.id)
                }
                .frame(minWidth: 180, maxWidth: 220)

                ScrollView {
                    let active = sections.first(where: { $0.id == selectedID }) ?? sections.first
                    VStack(alignment: .leading, spacing: 10) {
                        Text(active?.title ?? "Guide")
                            .font(.title3.weight(.semibold))
                        Text(active?.body ?? "")
                            .font(.body)
                            .textSelection(.enabled)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                }
            }
        }
        .frame(width: 660, height: 460)
        .onAppear {
            if selectedID == nil { selectedID = sections.first?.id }
        }
    }
}
