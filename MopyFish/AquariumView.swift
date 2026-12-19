import AppKit
import SwiftUI

struct AquariumView: View {
    @ObservedObject var brain: MopyFishBrain
    @State private var showManual = false
    @State private var showSettings = false
    @State private var showStore = false
    @State private var showPets = false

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
        .sheet(isPresented: $showStore) {
            AquariumStoreSheet(brain: brain)
        }
        .sheet(isPresented: $showPets) {
            PetRosterSheet(brain: brain)
        }
        .onReceive(NotificationCenter.default.publisher(for: .mopyOpenStore)) { _ in
            showStore = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .mopyOpenPets)) { _ in
            showPets = true
        }
    }

    private var topStatusBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: brain.mood.symbolName)
                    .foregroundStyle(brain.mood.tint)
                Text(brain.state.fishName)
                    .font(.headline)
                Text("• \(brain.mood.rawValue)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text("(\(brain.state.hoursLived)h)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.tertiary)
                    .help("\(brain.state.personality.rawValue) — \(brain.state.hoursLived) hours cared for")
            }

            Spacer()

            HStack(spacing: 10) {
                Button {
                    showStore = true
                } label: {
                    Label("\(brain.state.points) pts", systemImage: "bag.fill")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.yellow)
                }
                .buttonStyle(.plain)
                .help("Click to open the Aquarium Store and spend MOPy Points!")

                if brain.hasThermometer {
                    Label(String(format: "%.0f°F", brain.state.temperatureF), systemImage: "thermometer.medium")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(tempColor)
                }

                MeterPill(label: "Food", value: brain.state.hunger, color: .orange)
                MeterPill(label: "Energy", value: brain.state.energy, color: .cyan)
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
            // Custom 60 FPS Apple Metal GPU Aquarium Renderer (water, caustics, props, particles & 4K RCAS Photo Fish)
            MetalAquariumView(brain: brain)

            // Live Native 4K+ 3D Blender Parrot Fish & Tankmates overlay (click-through to Metal ripples!)
            if brain.state.renderMode == .blender3D4K {
                Fish3DOverlayView(brain: brain)
            }

            // HUD overlays (Metal GPU badge, Tamagotchi Status Alert, Sleep indicator, and Status Banner)
            VStack {
                HStack(alignment: .top) {
                    if let topAlert = brain.statusAlerts.first {
                        Label(topAlert, systemImage: "exclamationmark.bubble.fill")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.yellow)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Color.black.opacity(0.55))
                            .clipShape(Capsule())
                            .padding(10)
                    } else if brain.state.isSleeping {
                        Label("Zzz... Sleeping (Energy \(Int(brain.state.energy * 100))%)", systemImage: "moon.zzz.fill")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.indigo)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Color.black.opacity(0.55))
                            .clipShape(Capsule())
                            .padding(10)
                    }
                    Spacer()
                    let modeTag = brain.state.renderMode == .blender3D4K ? "4K 3D Blender" : "4K Metal"
                    let schoolCount = 1 + brain.state.tankmates.count
                    let schoolTag = schoolCount > 1 ? " • \(schoolCount) Fish" : ""
                    Label("\(modeTag)\(schoolTag) • \(brain.gpuName)", systemImage: brain.state.renderMode == .blender3D4K ? "cube.transparent.fill" : "gpu")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.65))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.black.opacity(0.40))
                        .clipShape(Capsule())
                        .padding(10)
                }
                Spacer()
                Text(brain.statusBanner)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.50))
                    .clipShape(Capsule())
                    .padding(.bottom, 10)
            }
            .allowsHitTesting(false)
        }
    }

    private var bottomControlBar: some View {
        HStack(spacing: 8) {
            // Core Tamagotchi Pet Care Actions
            Button {
                brain.feedRegular()
            } label: {
                Label("Feed", systemImage: "takeoutbag.and.cup.and.straw.fill")
            }
            .help("Drop food flakes — watch \(brain.state.fishName) swim up to eat! (⌘F)")

            Button {
                brain.feedHeartFood()
            } label: {
                let countBadge = brain.state.unlockAllAccessories ? "∞" : "\(brain.state.heartFoodCount)"
                Label("Heart (\(countBadge))", systemImage: "heart.circle.fill")
            }
            .disabled(!brain.hasHeartFood)
            .help(brain.hasHeartFood ? "Feed Special Heart Food treat!" : "Buy Special Heart Food in the Aquarium Store")

            Button {
                brain.playWithFish()
            } label: {
                Label("Play", systemImage: "sparkles")
            }
            .help("Play chase with \(brain.state.fishName) (+100% Mood, +40 pts) (⌘P)")

            Button {
                brain.toggleSleep()
            } label: {
                Label(brain.state.isSleeping ? "Wake" : "Sleep", systemImage: brain.state.isSleeping ? "sun.max.fill" : "moon.zzz.fill")
            }
            .help(brain.state.isSleeping ? "Turn tank lights back on (⌘L)" : "Dim tank lights for Nap Time to restore Energy (⌘L)")

            Button {
                brain.advanceOneHour()
            } label: {
                Label("+1 Hr", systemImage: "clock.arrow.circlepath")
            }
            .help("Advance virtual pet clock by 1 hour (Tamagotchi Next Hour) (⌘H)")

            if brain.hasThermometer {
                Divider().frame(height: 18)
                HStack(spacing: 3) {
                    Button {
                        brain.adjustTemperature(delta: -1)
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    .help("Cool water (-1°F)")

                    Button {
                        brain.adjustTemperature(delta: 1)
                    } label: {
                        Image(systemName: "plus.circle")
                    }
                    .help("Warm water (+1°F)")
                }
            }

            Spacer()

            // One-click 4K Photo / 4K 3D Blender mode toggle
            Button {
                brain.toggleRenderMode()
            } label: {
                Label(
                    brain.state.renderMode.shortLabel,
                    systemImage: brain.state.renderMode == .blender3D4K ? "cube.fill" : "sparkles.tv"
                )
            }
            .tint(brain.state.renderMode == .blender3D4K ? .cyan : .secondary)
            .help("Toggle between 4K Metal Super-Resolution Photo Fish and Live 4K 3D Blender Fish (⌘3)")

            // Aquarium Store & Multi-Fish Tankmates/Colors
            Button {
                showStore = true
            } label: {
                Label("Store", systemImage: "bag.fill")
            }
            .tint(.orange)
            .help("Spend MOPy Points on tank decor, food & supplies (⌘B)")

            Button {
                showPets = true
            } label: {
                Label("Fish & Colors", systemImage: "fish.fill")
            }
            .help("Change fish color, add tankmates, adopt or switch pets (⌘T)")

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
            .help("Original 1997 MOPy Fish Guide")

            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape")
            }
            .help("Settings, Unlock All, or Revive")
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
        HStack(spacing: 4) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            ProgressView(value: max(0, min(1, value)))
                .tint(value < 0.35 ? .red : color)
                .frame(width: 40)
        }
        .help("\(label): \(Int(max(0, min(1, value)) * 100))%")
    }
}

// MARK: - Aquarium Store Sheet

private struct AquariumStoreSheet: View {
    @ObservedObject var brain: MopyFishBrain
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("MOPy Aquarium Store")
                        .font(.title3.weight(.semibold))
                    Text("Spend MOPy Points earned by feeding, playing & caring for \(brain.state.fishName).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Label("\(brain.state.points) pts", systemImage: "star.circle.fill")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(.yellow)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.yellow.opacity(0.15))
                    .clipShape(Capsule())
            }
            .padding(16)
            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(StoreCategory.allCases, id: \.self) { category in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(category.rawValue)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)

                            ForEach(StoreItem.catalog.filter { $0.category == category }) { item in
                                StoreItemRow(brain: brain, item: item)
                            }
                        }
                    }
                }
                .padding(16)
            }

            Divider()
            HStack {
                Button {
                    brain.earnMopyPoints(200)
                } label: {
                    Label("+200 MOPy Bonus", systemImage: "printer.fill")
                }
                .help("Classic HP MOPy printing reward (+200 points)")

                Spacer()

                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(14)
        }
        .frame(width: 610, height: 610)
    }
}

private struct StoreItemRow: View {
    @ObservedObject var brain: MopyFishBrain
    let item: StoreItem

    private var isOwned: Bool {
        !item.isConsumable && brain.ownsDecor(item.id)
    }

    private var isEquipped: Bool {
        !item.isConsumable && brain.isDecorActive(item.id)
    }

    private var stockCount: Int {
        switch item.id {
        case "heartFood": return brain.state.heartFoodCount
        case "medicine": return brain.state.medicineCount
        case "cleaner": return brain.state.waterCleanerCount
        default: return 0
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.blue.opacity(0.14))
                    .frame(width: 52, height: 52)

                if let spriteName = item.spriteName, let img = brain.loadSprite(named: spriteName) {
                    Image(nsImage: img)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 40, height: 40)
                } else {
                    Image(systemName: item.symbolName)
                        .font(.title2)
                        .foregroundStyle(item.id == "heartFood" ? .pink : (item.id == "medicine" ? .green : .cyan))
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(item.name)
                        .font(.subheadline.weight(.semibold))
                    if item.isConsumable {
                        Text("Owned: \(stockCount)")
                            .font(.caption2.monospacedDigit())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color.secondary.opacity(0.16))
                            .clipShape(Capsule())
                    } else if isOwned {
                        Text("Owned")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.green)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color.green.opacity(0.15))
                            .clipShape(Capsule())
                    }
                }
                Text(item.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if !item.isConsumable && isOwned {
                Button(isEquipped ? "In Tank ✓" : "Place in Tank") {
                    brain.toggleEquipItem(item.id)
                }
                .buttonStyle(.bordered)
                .tint(isEquipped ? .green : .accentColor)
                .controlSize(.small)
            } else {
                HStack(spacing: 6) {
                    if item.isConsumable && (stockCount > 0 || brain.state.unlockAllAccessories) {
                        Button("Use") {
                            switch item.id {
                            case "heartFood": brain.feedHeartFood()
                            case "medicine": brain.useMedicine()
                            case "cleaner": brain.cleanTank()
                            default: break
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    Button {
                        brain.buyStoreItem(item)
                    } label: {
                        Text("Buy • \(item.price) pts")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(brain.state.points < item.price)
                    .controlSize(.small)
                }
            }
        }
        .padding(10)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

// MARK: - Tamagotchi Pet Adoption & Roster Sheet

private struct PetRosterSheet: View {
    @ObservedObject var brain: MopyFishBrain
    @Environment(\.dismiss) private var dismiss
    @State private var newName: String = ""
    @State private var selectedPersonality: FishPersonality = .playful
    @State private var mateName: String = ""
    @State private var mateColor: FishColorPreset = .electricBlue
    @State private var mateSize: Double = 0.72

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Fish Colors, Tankmates & Play Land")
                        .font(.title3.weight(.semibold))
                    Text("Change \(brain.state.fishName)'s color live, add companion fish to your tank, or adopt new pets.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Close") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(16)
            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // 1. Live Fish Color & 4K Render Mode Customizer
                    GroupBox("Customize \(brain.state.fishName)'s Color & 4K Mode") {
                        VStack(alignment: .leading, spacing: 10) {
                            Picker("4K Render Mode", selection: Binding(
                                get: { brain.state.renderMode },
                                set: { brain.setRenderMode($0) }
                            )) {
                                ForEach(FishRenderMode.allCases) { mode in
                                    Text(mode.rawValue).tag(mode)
                                }
                            }
                            .pickerStyle(.segmented)

                            HStack(spacing: 8) {
                                ForEach(FishColorPreset.allCases) { preset in
                                    Button {
                                        brain.applyColorPreset(preset)
                                    } label: {
                                        VStack(spacing: 3) {
                                            Circle()
                                                .fill(preset.swatch)
                                                .frame(width: 22, height: 22)
                                                .overlay(
                                                    Circle().stroke(
                                                        abs(brain.state.fishHueDegrees - preset.hueDegrees) < 6
                                                            && abs(brain.state.fishSaturation - preset.saturationScale) < 0.2
                                                            ? Color.white : Color.clear,
                                                        lineWidth: 2
                                                    )
                                                )
                                            Text(preset.rawValue.components(separatedBy: " ").last ?? "")
                                                .font(.system(size: 9))
                                                .lineLimit(1)
                                        }
                                        .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(.plain)
                                    .help(preset.rawValue)
                                }
                            }

                            HStack(spacing: 10) {
                                Text("Hue")
                                    .font(.caption)
                                    .frame(width: 36, alignment: .leading)
                                Slider(
                                    value: Binding(
                                        get: { brain.state.fishHueDegrees },
                                        set: { brain.setFishColor(hueDegrees: $0, saturation: brain.state.fishSaturation) }
                                    ),
                                    in: 0...360
                                )
                                Text("\(Int(brain.state.fishHueDegrees))°")
                                    .font(.caption.monospacedDigit())
                                    .frame(width: 34, alignment: .trailing)
                            }

                            HStack(spacing: 10) {
                                Text("Vivid")
                                    .font(.caption)
                                    .frame(width: 36, alignment: .leading)
                                Slider(
                                    value: Binding(
                                        get: { brain.state.fishSaturation },
                                        set: { brain.setFishColor(hueDegrees: brain.state.fishHueDegrees, saturation: $0) }
                                    ),
                                    in: 0.1...1.4
                                )
                                Text("\(Int(brain.state.fishSaturation * 100))%")
                                    .font(.caption.monospacedDigit())
                                    .frame(width: 34, alignment: .trailing)
                            }
                        }
                        .padding(6)
                    }

                    // 2. Add Other Fish (Live Tankmates Swimming Together!)
                    GroupBox("Tankmates Swimming Together (\(brain.state.tankmates.count)/5)") {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 8) {
                                TextField("Buddy Name (e.g. Dory, Goldie)", text: $mateName)
                                    .textFieldStyle(.roundedBorder)

                                Picker("Color", selection: $mateColor) {
                                    ForEach(FishColorPreset.allCases) { p in
                                        Text(p.rawValue).tag(p)
                                    }
                                }
                                .frame(width: 150)

                                Picker("Size", selection: $mateSize) {
                                    Text("Baby").tag(0.56)
                                    Text("Medium").tag(0.72)
                                    Text("Large").tag(0.88)
                                }
                                .frame(width: 90)

                                Button("Add Fish") {
                                    brain.addTankmate(name: mateName, preset: mateColor, scale: mateSize)
                                    mateName = ""
                                }
                                .buttonStyle(.borderedProminent)
                                .disabled(brain.state.tankmates.count >= 5)
                                .controlSize(.small)
                            }

                            if brain.state.tankmates.isEmpty {
                                Text("No tankmates yet — add colorful companion fish to swim and chase food with \(brain.state.fishName)!")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            } else {
                                ForEach(brain.state.tankmates) { mate in
                                    HStack(spacing: 10) {
                                        Circle()
                                            .fill(Color(hue: fmod(0.05 + mate.hueDegrees / 360.0, 1.0), saturation: min(1.0, mate.saturationScale * 0.85), brightness: 0.95))
                                            .frame(width: 14, height: 14)
                                        Text(mate.name)
                                            .font(.subheadline.weight(.medium))
                                        Text("Size \(Int(mate.scale * 100))% • Hue \(Int(mate.hueDegrees))°")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                        Spacer()
                                        Button("Next Color") {
                                            let nextHue = (mate.hueDegrees + 55.0).truncatingRemainder(dividingBy: 360.0)
                                            brain.updateTankmateColor(id: mate.id, hueDegrees: nextHue, saturation: 1.1)
                                        }
                                        .buttonStyle(.bordered)
                                        .controlSize(.mini)

                                        Button(role: .destructive) {
                                            brain.removeTankmate(id: mate.id)
                                        } label: {
                                            Image(systemName: "trash")
                                        }
                                        .buttonStyle(.bordered)
                                        .controlSize(.mini)
                                    }
                                }
                            }
                        }
                        .padding(6)
                    }

                    // 3. Live Tamagotchi Status Report for active fish
                    GroupBox("Status Report — \(brain.state.fishName) (\(brain.state.personality.rawValue))") {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 16) {
                                StatBadge(title: "Food", pct: brain.state.hunger, color: .orange)
                                StatBadge(title: "Energy", pct: brain.state.energy, color: .cyan)
                                StatBadge(title: "Mood", pct: brain.state.happiness, color: .pink)
                                StatBadge(title: "Health", pct: brain.state.health, color: .green)
                                StatBadge(title: "Tank", pct: brain.state.cleanliness, color: .blue)
                            }
                            if brain.statusAlerts.isEmpty {
                                Label("\(brain.state.fishName) is happy, healthy, and thriving!", systemImage: "checkmark.seal.fill")
                                    .font(.caption)
                                    .foregroundStyle(.green)
                            } else {
                                ForEach(brain.statusAlerts, id: \.self) { alert in
                                    Label(alert, systemImage: "exclamationmark.triangle.fill")
                                        .font(.caption)
                                        .foregroundStyle(.orange)
                                }
                            }
                        }
                        .padding(6)
                    }

                    // Saved Fish Profiles (Tamagotchi Load)
                    GroupBox("Your Saved Fish (\(brain.savedPets.count))") {
                        VStack(spacing: 8) {
                            ForEach(brain.savedPets) { pet in
                                HStack {
                                    Image(systemName: pet.personality.symbolName)
                                        .foregroundStyle(pet.id == brain.state.id ? .orange : .secondary)
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 6) {
                                            Text(pet.fishName)
                                                .font(.subheadline.weight(.semibold))
                                            if pet.id == brain.state.id {
                                                Text("Active")
                                                    .font(.caption2.weight(.semibold))
                                                    .foregroundStyle(.green)
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 1)
                                                    .background(Color.green.opacity(0.15))
                                                    .clipShape(Capsule())
                                            }
                                        }
                                        Text("\(pet.personality.rawValue) • Hour \(pet.hoursLived) • Food \(Int(pet.hunger * 100))% • Energy \(Int(pet.energy * 100))% • Mood \(Int(pet.happiness * 100))%")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if pet.id != brain.state.id {
                                        Button("Load") {
                                            brain.switchToFish(id: pet.id)
                                        }
                                        .buttonStyle(.borderedProminent)
                                        .controlSize(.small)

                                        Button(role: .destructive) {
                                            brain.deleteSavedFish(id: pet.id)
                                        } label: {
                                            Image(systemName: "trash")
                                        }
                                        .buttonStyle(.bordered)
                                        .controlSize(.small)
                                    }
                                }
                                .padding(.vertical, 3)
                            }
                        }
                        .padding(6)
                    }

                    // Adopt a New Fish (Tamagotchi Create)
                    GroupBox("Adopt a New Fish") {
                        VStack(alignment: .leading, spacing: 10) {
                            TextField("New Fish Name (e.g. Coral, Bubbles, Spike)", text: $newName)
                                .textFieldStyle(.roundedBorder)

                            Picker("Personality", selection: $selectedPersonality) {
                                ForEach(FishPersonality.allCases) { p in
                                    Text(p.rawValue).tag(p)
                                }
                            }
                            .pickerStyle(.segmented)

                            Text(selectedPersonality.tagline)
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            HStack {
                                Text("Starts: Food \(Int(selectedPersonality.startingHunger * 100))% • Energy \(Int(selectedPersonality.startingEnergy * 100))% • Mood \(Int(selectedPersonality.startingHappiness * 100))%")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Button("Adopt Fish") {
                                    brain.adoptNewFish(name: newName, personality: selectedPersonality)
                                    newName = ""
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                            }
                        }
                        .padding(6)
                    }
                }
                .padding(16)
            }
        }
        .frame(width: 610, height: 610)
    }
}

private struct StatBadge: View {
    let title: String
    let pct: Double
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text("\(Int(max(0, min(1, pct)) * 100))%")
                .font(.subheadline.monospacedDigit().weight(.semibold))
                .foregroundStyle(pct < 0.35 ? .red : color)
        }
    }
}

// MARK: - Settings & Manual Sheets

private struct FishSettingsSheet: View {
    @ObservedObject var brain: MopyFishBrain
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("MOPy Fish Settings")
                .font(.title3.weight(.semibold))

            Form {
                TextField("Fish Name:", text: $brain.state.fishName)

                Picker("4K Render Mode", selection: Binding(
                    get: { brain.state.renderMode },
                    set: { brain.setRenderMode($0) }
                )) {
                    ForEach(FishRenderMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }

                Toggle("Unlock All Tank Accessories", isOn: Binding(
                    get: { brain.state.unlockAllAccessories },
                    set: { brain.toggleUnlockAll($0) }
                ))

                HStack(spacing: 8) {
                    AccessoryPill(name: "Plant", unlocked: brain.hasPlant)
                    AccessoryPill(name: "Bubbles", unlocked: brain.hasBubbles)
                    AccessoryPill(name: "Thermo", unlocked: brain.hasThermometer)
                    AccessoryPill(name: "Shell", unlocked: brain.hasShell)
                    AccessoryPill(name: "Chest", unlocked: brain.hasChest)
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
                    brain.saveState()
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 470, height: 390)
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

extension Notification.Name {
    static let mopyOpenStore = Notification.Name("mopyOpenStore")
    static let mopyOpenPets = Notification.Name("mopyOpenPets")
}
