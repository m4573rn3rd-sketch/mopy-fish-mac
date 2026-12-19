import AppKit
import AVFoundation
import Foundation
import Metal
import SwiftUI

enum MopyMetadata {
    static let appName = "MOPy Fish"
    static let version = "1.1.0"
    static let developerName = "Brandon McClain"
    static let developerEmail = "m4573rn3rd@gmail.com"
    static let repositoryURL = "https://github.com/m4573rn3rd-sketch/mopy-fish-mac"
    static let copyright = "Copyright © 2026 Brandon McClain (m4573rn3rd@gmail.com)"
}

/// Virtual pet personalities inspired by Tamagotchi Play Land (Dog / Cat / Bunny archetypes).
enum FishPersonality: String, CaseIterable, Codable, Identifiable {
    case playful = "Playful Parrot"
    case chill = "Chill Parrot"
    case foodie = "Foodie Parrot"

    var id: String { rawValue }

    var tagline: String {
        switch self {
        case .playful: return "Loyal & energetic — starts 100% Happy, works up an appetite fast."
        case .chill: return "Laid-back thinker — starts Sleepy (20% Energy), easygoing appetite."
        case .foodie: return "Loves snacks & treats — starts Hungry (15% Food), warms up when fed."
        }
    }

    var symbolName: String {
        switch self {
        case .playful: return "sparkles"
        case .chill: return "moon.stars.fill"
        case .foodie: return "fork.knife.circle.fill"
        }
    }

    var startingHunger: Double {
        switch self {
        case .playful: return 0.25   // High hunger (like Dog: 80 hunger -> 20% full)
        case .chill: return 0.70     // Low hunger (like Cat: 30 hunger -> 70% full)
        case .foodie: return 0.15    // Very hungry (like Bunny: 100 hunger -> 15% full)
        }
    }

    var startingEnergy: Double {
        switch self {
        case .playful: return 0.55
        case .chill: return 0.20     // Laid-back & sleepy (like Cat: 100 tiredness)
        case .foodie: return 0.55
        }
    }

    var startingHappiness: Double {
        switch self {
        case .playful: return 1.00   // Starts ecstatic (like Dog: 100 happiness)
        case .chill: return 0.55
        case .foodie: return 0.30    // Needs snacks to cheer up (like Bunny: 30 happiness)
        }
    }
}

enum MopyMood: String, CaseIterable {
    case happy = "Happy"
    case playful = "Playful"
    case content = "Content"
    case sleeping = "Sleeping"
    case sleepy = "Sleepy"
    case hungry = "Hungry"
    case sulking = "Sulking (SFA)"
    case startled = "Startled"
    case sluggish = "Sluggish (Cold)"
    case sick = "Sick"
    case deceased = "Floating"

    var symbolName: String {
        switch self {
        case .happy, .playful: return "heart.fill"
        case .content: return "face.smiling"
        case .sleeping: return "moon.zzz.fill"
        case .sleepy: return "zzz"
        case .hungry: return "fork.knife"
        case .sulking: return "cloud.rain"
        case .startled: return "bolt.fill"
        case .sluggish: return "snowflake"
        case .sick: return "bandage"
        case .deceased: return "xmark.octagon"
        }
    }

    var tint: Color {
        switch self {
        case .happy: return .green
        case .playful: return .pink
        case .content: return .cyan
        case .sleeping: return .indigo
        case .sleepy: return .blue
        case .hungry: return .orange
        case .sulking: return .purple
        case .startled: return .yellow
        case .sluggish: return .blue
        case .sick, .deceased: return .red
        }
    }
}

enum StoreCategory: String, CaseIterable {
    case tankDecor = "Tank Accessories & Decor"
    case supplies = "Pet Food & Care Supplies"
}

struct StoreItem: Identifiable, Equatable {
    let id: String
    let name: String
    let subtitle: String
    let price: Int
    let category: StoreCategory
    let spriteName: String?
    let symbolName: String
    let isConsumable: Bool
    let packQuantity: Int

    static let catalog: [StoreItem] = [
        // Permanent tank accessories & decor
        StoreItem(
            id: "plant",
            name: "Lava Rock & Plant",
            subtitle: "Classic volcanic rock with lush aquatic greens.",
            price: 400,
            category: .tankDecor,
            spriteName: "PLANT",
            symbolName: "leaf.fill",
            isConsumable: false,
            packQuantity: 1
        ),
        StoreItem(
            id: "bubbles",
            name: "Air Stone & Bubbles",
            subtitle: "Animated rising bubbles with relaxing aquarium audio.",
            price: 600,
            category: .tankDecor,
            spriteName: "BUB1",
            symbolName: "bubbles.and.sparkles.fill",
            isConsumable: false,
            packQuantity: 1
        ),
        StoreItem(
            id: "thermometer",
            name: "Thermometer & Heater",
            subtitle: "Glass thermometer plus live tank heater controls (70–75°F).",
            price: 800,
            category: .tankDecor,
            spriteName: "THERM",
            symbolName: "thermometer.medium",
            isConsumable: false,
            packQuantity: 1
        ),
        StoreItem(
            id: "shell",
            name: "Coral Sea Shell",
            subtitle: "Classic 1997 MOPy scallop shell ornament for the tank floor.",
            price: 1000,
            category: .tankDecor,
            spriteName: "SHELL",
            symbolName: "fossil.shell.fill",
            isConsumable: false,
            packQuantity: 1
        ),
        StoreItem(
            id: "chest",
            name: "Sunken Treasure Chest",
            subtitle: "Overflowing golden pirate chest on the seabed.",
            price: 1400,
            category: .tankDecor,
            spriteName: "CHEST",
            symbolName: "shippingbox.fill",
            isConsumable: false,
            packQuantity: 1
        ),
        // Consumable virtual pet supplies
        StoreItem(
            id: "heartFood",
            name: "Special Heart Food (×5)",
            subtitle: "Gourmet treats that max Mood & Fullness and spark joyful tricks.",
            price: 200,
            category: .supplies,
            spriteName: nil,
            symbolName: "heart.circle.fill",
            isConsumable: true,
            packQuantity: 5
        ),
        StoreItem(
            id: "medicine",
            name: "Fish Vitamins (×3)",
            subtitle: "Cures illness and restores Health to 100% + Energy boost.",
            price: 180,
            category: .supplies,
            spriteName: nil,
            symbolName: "cross.case.fill",
            isConsumable: true,
            packQuantity: 3
        ),
        StoreItem(
            id: "cleaner",
            name: "Water Purifier (×2)",
            subtitle: "Clears murky water instantly for a sparkling, healthy tank.",
            price: 150,
            category: .supplies,
            spriteName: nil,
            symbolName: "drop.halffull",
            isConsumable: true,
            packQuantity: 2
        )
    ]

    static let allDecorIDs: Set<String> = Set(catalog.filter { !$0.isConsumable }.map(\.id))
}

struct FoodFlake: Identifiable {
    let id = UUID()
    var x: CGFloat   // normalized 0...1
    var y: CGFloat   // normalized 0...1
    var drift: CGFloat
    var size: CGFloat
    var isHeartFood: Bool
    var age: Int = 0
}

struct FloatingHeart: Identifiable {
    let id = UUID()
    var x: CGFloat
    var y: CGFloat
    var opacity: Double
}

enum FishRenderMode: String, CaseIterable, Codable, Identifiable {
    case classic4KMetal = "4K Photo (Metal)"
    case blender3D4K = "4K 3D (Blender)"

    var id: String { rawValue }
    var shortLabel: String {
        switch self {
        case .classic4KMetal: return "4K Photo"
        case .blender3D4K: return "4K 3D"
        }
    }
}

enum FishColorPreset: String, CaseIterable, Identifiable {
    case classicCoral = "Classic Coral"
    case goldenSunburst = "Golden Sunburst"
    case emeraldJade = "Emerald Jade"
    case electricBlue = "Electric Blue"
    case royalAmethyst = "Royal Amethyst"
    case sakuraPink = "Sakura Pink"
    case silverPearl = "Silver Pearl"

    var id: String { rawValue }

    var hueDegrees: Double {
        switch self {
        case .classicCoral: return 0.0
        case .goldenSunburst: return 36.0
        case .emeraldJade: return 122.0
        case .electricBlue: return 204.0
        case .royalAmethyst: return 274.0
        case .sakuraPink: return 332.0
        case .silverPearl: return 0.0
        }
    }

    var saturationScale: Double {
        switch self {
        case .silverPearl: return 0.14
        case .goldenSunburst, .electricBlue: return 1.15
        default: return 1.05
        }
    }

    var swatch: Color {
        switch self {
        case .classicCoral: return .orange
        case .goldenSunburst: return .yellow
        case .emeraldJade: return .green
        case .electricBlue: return .blue
        case .royalAmethyst: return .purple
        case .sakuraPink: return .pink
        case .silverPearl: return .gray
        }
    }
}

struct TankmateFish: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var name: String
    var hueDegrees: Double
    var saturationScale: Double
    var scale: Double      // 0.55 = Baby, 0.72 = Medium, 0.88 = Large
    var depthLayer: Double // -1 back .. +1 front
}

struct TankmateRuntime {
    var clip: MopyClip?
    var frameCursor: Int = 0
    var loopRemaining: Int = 2
    var currentFrameNumber: Int = 1
    var previousFrameNumber: Int = 1
    var currentFrameImage: NSImage?
    var previousFrameImage: NSImage?
    var lastFrameTimestamp: CFTimeInterval = CACurrentMediaTime()
    var offset: CGSize = .zero
    var targetOffset: CGSize = .zero
    var swimPhase: Double = 0.0
}

struct TankmateRenderSnapshot {
    let id: UUID
    let name: String
    let hueDegrees: Float
    let saturationScale: Float
    let scale: Float
    let depthLayer: Float
    let currentFrameNumber: Int
    let previousFrameNumber: Int
    let currentFrameImage: NSImage?
    let previousFrameImage: NSImage?
    let lastFrameTimestamp: CFTimeInterval
    let offset: CGSize
}

struct PersistedMopyState: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var fishName: String = "MOPy"
    var personality: FishPersonality = .playful
    var fishHueDegrees: Double = 0.0
    var fishSaturation: Double = 1.0
    var renderMode: FishRenderMode = .classic4KMetal
    var tankmates: [TankmateFish] = []
    var points: Int = 650
    var hunger: Double = 0.80        // 1.0 = full, 0.0 = starving
    var energy: Double = 0.85        // 1.0 = rested, 0.0 = exhausted
    var happiness: Double = 0.80     // 1.0 = ecstatic, 0.0 = SFA/sulking
    var health: Double = 1.0         // 1.0 = healthy, 0.0 = deceased
    var cleanliness: Double = 1.0    // 1.0 = crystal clear, 0.0 = murky
    var hoursLived: Int = 0
    var isSleeping: Bool = false
    var temperatureF: Double = 73.0  // ideal 70..75 F
    var soundEnabled: Bool = true
    var unlockAllAccessories: Bool = false
    var metalCausticsEnabled: Bool = true
    var ownedItems: Set<String> = ["plant"]
    var equippedItems: Set<String> = ["plant"]
    var heartFoodCount: Int = 2
    var medicineCount: Int = 1
    var waterCleanerCount: Int = 1
    var lastInteractionDate: Date = Date()
    var lastFedDate: Date = Date()
    var recentGoodDays: Int = 1

    init(
        id: UUID = UUID(),
        fishName: String = "MOPy",
        personality: FishPersonality = .playful,
        fishHueDegrees: Double = 0.0,
        fishSaturation: Double = 1.0,
        renderMode: FishRenderMode = .classic4KMetal,
        tankmates: [TankmateFish] = [],
        points: Int = 650,
        hunger: Double = 0.80,
        energy: Double = 0.85,
        happiness: Double = 0.80,
        health: Double = 1.0,
        cleanliness: Double = 1.0,
        hoursLived: Int = 0,
        isSleeping: Bool = false,
        temperatureF: Double = 73.0,
        soundEnabled: Bool = true,
        unlockAllAccessories: Bool = false,
        metalCausticsEnabled: Bool = true,
        ownedItems: Set<String> = ["plant"],
        equippedItems: Set<String> = ["plant"],
        heartFoodCount: Int = 2,
        medicineCount: Int = 1,
        waterCleanerCount: Int = 1,
        lastInteractionDate: Date = Date(),
        lastFedDate: Date = Date(),
        recentGoodDays: Int = 1
    ) {
        self.id = id
        self.fishName = fishName
        self.personality = personality
        self.fishHueDegrees = fishHueDegrees
        self.fishSaturation = fishSaturation
        self.renderMode = renderMode
        self.tankmates = tankmates
        self.points = points
        self.hunger = hunger
        self.energy = energy
        self.happiness = happiness
        self.health = health
        self.cleanliness = cleanliness
        self.hoursLived = hoursLived
        self.isSleeping = isSleeping
        self.temperatureF = temperatureF
        self.soundEnabled = soundEnabled
        self.unlockAllAccessories = unlockAllAccessories
        self.metalCausticsEnabled = metalCausticsEnabled
        self.ownedItems = ownedItems
        self.equippedItems = equippedItems
        self.heartFoodCount = heartFoodCount
        self.medicineCount = medicineCount
        self.waterCleanerCount = waterCleanerCount
        self.lastInteractionDate = lastInteractionDate
        self.lastFedDate = lastFedDate
        self.recentGoodDays = recentGoodDays
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        fishName = try c.decodeIfPresent(String.self, forKey: .fishName) ?? "MOPy"
        personality = try c.decodeIfPresent(FishPersonality.self, forKey: .personality) ?? .playful
        fishHueDegrees = try c.decodeIfPresent(Double.self, forKey: .fishHueDegrees) ?? 0.0
        fishSaturation = try c.decodeIfPresent(Double.self, forKey: .fishSaturation) ?? 1.0
        renderMode = try c.decodeIfPresent(FishRenderMode.self, forKey: .renderMode) ?? .classic4KMetal
        tankmates = try c.decodeIfPresent([TankmateFish].self, forKey: .tankmates) ?? []
        points = try c.decodeIfPresent(Int.self, forKey: .points) ?? 650
        hunger = try c.decodeIfPresent(Double.self, forKey: .hunger) ?? 0.80
        energy = try c.decodeIfPresent(Double.self, forKey: .energy) ?? 0.85
        happiness = try c.decodeIfPresent(Double.self, forKey: .happiness) ?? 0.80
        health = try c.decodeIfPresent(Double.self, forKey: .health) ?? 1.0
        cleanliness = try c.decodeIfPresent(Double.self, forKey: .cleanliness) ?? 1.0
        hoursLived = try c.decodeIfPresent(Int.self, forKey: .hoursLived) ?? 0
        isSleeping = try c.decodeIfPresent(Bool.self, forKey: .isSleeping) ?? false
        temperatureF = try c.decodeIfPresent(Double.self, forKey: .temperatureF) ?? 73.0
        soundEnabled = try c.decodeIfPresent(Bool.self, forKey: .soundEnabled) ?? true
        unlockAllAccessories = try c.decodeIfPresent(Bool.self, forKey: .unlockAllAccessories) ?? false
        metalCausticsEnabled = try c.decodeIfPresent(Bool.self, forKey: .metalCausticsEnabled) ?? true
        ownedItems = try c.decodeIfPresent(Set<String>.self, forKey: .ownedItems) ?? ["plant"]
        equippedItems = try c.decodeIfPresent(Set<String>.self, forKey: .equippedItems) ?? ["plant"]
        heartFoodCount = try c.decodeIfPresent(Int.self, forKey: .heartFoodCount) ?? 2
        medicineCount = try c.decodeIfPresent(Int.self, forKey: .medicineCount) ?? 1
        waterCleanerCount = try c.decodeIfPresent(Int.self, forKey: .waterCleanerCount) ?? 1
        lastInteractionDate = try c.decodeIfPresent(Date.self, forKey: .lastInteractionDate) ?? Date()
        lastFedDate = try c.decodeIfPresent(Date.self, forKey: .lastFedDate) ?? Date()
        recentGoodDays = try c.decodeIfPresent(Int.self, forKey: .recentGoodDays) ?? 1
    }
}

@MainActor
final class MopyFishBrain: ObservableObject {
    // Classic point thresholds (preserved alongside the Aquarium Store!)
    static let plantUnlockPoints = 800
    static let bubblesUnlockPoints = 1600
    static let thermoUnlockPoints = 2400
    static let heartFoodUnlockPoints = 3200

    @Published var state: PersistedMopyState
    @Published var savedPets: [PersistedMopyState] = []
    @Published var currentFrameNumber: Int = 1
    @Published var previousFrameNumber: Int = 1
    @Published var lastFrameTimestamp: CFTimeInterval = CACurrentMediaTime()
    @Published var currentClipName: String = "FFRACLP"
    @Published var currentFrameImage: NSImage?
    @Published var previousFrameImage: NSImage?
    @Published var bubbleFrameIndex: Int = 1
    @Published var fishOffset: CGSize = .zero
    @Published var isFlippedHorizontally: Bool = false
    @Published var flakes: [FoodFlake] = []
    @Published var hearts: [FloatingHeart] = []
    @Published var statusBanner: String = "Welcome back! Feed, Play, Nap, or visit the Store to decorate your tank."
    private var tankmateRuntimes: [UUID: TankmateRuntime] = [:]

    var tankmateSnapshots: [TankmateRenderSnapshot] {
        state.tankmates.map { mate in
            let rt = tankmateRuntimes[mate.id]
            return TankmateRenderSnapshot(
                id: mate.id,
                name: mate.name,
                hueDegrees: Float(mate.hueDegrees),
                saturationScale: Float(mate.saturationScale),
                scale: Float(mate.scale),
                depthLayer: Float(mate.depthLayer),
                currentFrameNumber: rt?.currentFrameNumber ?? 1,
                previousFrameNumber: rt?.previousFrameNumber ?? 1,
                currentFrameImage: rt?.currentFrameImage,
                previousFrameImage: rt?.previousFrameImage,
                lastFrameTimestamp: rt?.lastFrameTimestamp ?? lastFrameTimestamp,
                offset: rt?.offset ?? .zero
            )
        }
    }

    /// Natural video cadence (seconds per REALsync frame). Metal interpolates smoothly at 60 FPS between frames.
    static let baseFrameInterval: TimeInterval = 1.0 / 11.5

    let graph: MopyAnimationGraph
    let manualSections: [MopyManualParser.Section]
    let gpuName: String = MTLCreateSystemDefaultDevice()?.name ?? "Metal GPU"

    private let defaultsKey = "mopy_fish_mac_state_v1"
    private let rosterDefaultsKey = "mopy_fish_mac_roster_v1"
    private let resourceBundle: Bundle
    private let frameCache = NSCache<NSNumber, NSImage>()
    private var animationTimer: Timer?
    private var simTimer: Timer?
    private var audioPlayer: AVAudioPlayer?

    // REALsync playback cursor
    private var currentClip: MopyClip?
    private var frameCursor: Int = 0
    private var loopRemaining: Int = 1
    private var desiredGoalClipID: Int?
    private var pendingFeedRequest: Bool = false
    private var pendingStartle: Bool = false
    private var pendingPlayInteract: Bool = false
    private var recentRapidClicks: Int = 0
    private var lastClickTime: Date = .distantPast
    private var swimTargetOffset: CGSize = .zero
    private var manualDriftExpiresAt: Date = .distantPast
    private var tickCount: Int = 0
    private let startTime = CACurrentMediaTime()

    // Accessory visibility: unlocked via Store purchase, Unlock All switch, or classic points threshold
    func ownsDecor(_ id: String) -> Bool {
        if state.unlockAllAccessories { return true }
        if state.ownedItems.contains(id) { return true }
        switch id {
        case "plant": return state.points >= Self.plantUnlockPoints
        case "bubbles": return state.points >= Self.bubblesUnlockPoints
        case "thermometer": return state.points >= Self.thermoUnlockPoints
        default: return false
        }
    }

    func isDecorActive(_ id: String) -> Bool {
        if state.unlockAllAccessories {
            return state.equippedItems.contains(id)
        }
        return ownsDecor(id) && state.equippedItems.contains(id)
    }

    var hasPlant: Bool {
        state.unlockAllAccessories
            ? state.equippedItems.contains("plant")
            : ((state.ownedItems.contains("plant") && state.equippedItems.contains("plant")) || state.points >= Self.plantUnlockPoints)
    }
    var hasBubbles: Bool {
        state.unlockAllAccessories
            ? state.equippedItems.contains("bubbles")
            : ((state.ownedItems.contains("bubbles") && state.equippedItems.contains("bubbles")) || state.points >= Self.bubblesUnlockPoints)
    }
    var hasThermometer: Bool {
        state.unlockAllAccessories
            ? state.equippedItems.contains("thermometer")
            : ((state.ownedItems.contains("thermometer") && state.equippedItems.contains("thermometer")) || state.points >= Self.thermoUnlockPoints)
    }
    var hasShell: Bool {
        (state.unlockAllAccessories || state.ownedItems.contains("shell")) && state.equippedItems.contains("shell")
    }
    var hasChest: Bool {
        (state.unlockAllAccessories || state.ownedItems.contains("chest")) && state.equippedItems.contains("chest")
    }
    var hasHeartFood: Bool {
        state.unlockAllAccessories || state.heartFoodCount > 0 || state.points >= Self.heartFoodUnlockPoints
    }

    var mood: MopyMood {
        if state.health <= 0.01 { return .deceased }
        if state.health < 0.35 { return .sick }
        if state.isSleeping { return .sleeping }
        if pendingStartle || recentRapidClicks >= 4 { return .startled }
        if state.temperatureF < 67.0 || state.temperatureF > 80.0 { return .sluggish }
        if state.hunger < 0.35 { return .hungry }
        if state.energy < 0.35 { return .sleepy }
        if state.happiness < 0.35 { return .sulking }
        if !hearts.isEmpty || state.happiness > 0.90 { return .playful }
        if state.happiness >= 0.65 { return .happy }
        return .content
    }

    /// Tamagotchi-style live status report warnings (just like Play Land's STATUS REPORT).
    var statusAlerts: [String] {
        var alerts: [String] = []
        if state.health <= 0.01 {
            alerts.append("\(state.fishName) needs to be revived!")
            return alerts
        }
        if state.health < 0.45 {
            alerts.append("\(state.fishName) feels sick — give Fish Vitamins!")
        }
        if state.hunger < 0.50 {
            alerts.append("\(state.fishName) is hungry!")
        }
        if state.energy < 0.50 {
            alerts.append("\(state.fishName) is sleepy!")
        }
        if state.happiness < 0.50 {
            alerts.append("\(state.fishName) is feeling down — time to play!")
        }
        if state.cleanliness < 0.55 {
            alerts.append("Tank water is getting murky — use a Water Purifier!")
        }
        return alerts
    }

    init(
        bundle: Bundle = .main,
        graphOverride: MopyAnimationGraph? = nil,
        startTimers: Bool = true
    ) {
        self.resourceBundle = bundle
        self.frameCache.countLimit = 180

        let initialState: PersistedMopyState
        if let data = UserDefaults.standard.data(forKey: defaultsKey),
           let decoded = try? JSONDecoder().decode(PersistedMopyState.self, from: data) {
            initialState = decoded
        } else {
            initialState = PersistedMopyState()
        }
        self.state = initialState

        var initialRoster: [PersistedMopyState] = []
        if let rosterData = UserDefaults.standard.data(forKey: rosterDefaultsKey),
           let decodedRoster = try? JSONDecoder().decode([PersistedMopyState].self, from: rosterData) {
            initialRoster = decodedRoster
        }
        if !initialRoster.contains(where: { $0.id == initialState.id }) {
            initialRoster.insert(initialState, at: 0)
        }
        self.savedPets = initialRoster

        if let graphOverride {
            self.graph = graphOverride
        } else if let datURL = Self.locateResource("mopyfish", ext: "dat", in: bundle),
                  let text = try? String(contentsOf: datURL, encoding: .isoLatin1) {
            self.graph = MopyAnimationGraph.parse(contents: text)
        } else {
            self.graph = MopyAnimationGraph(clipsByID: [:], clipsByName: [:])
        }

        if let manualURL = Self.locateResource("manual_en", ext: "txt", in: bundle),
           let manualText = try? String(contentsOf: manualURL, encoding: .isoLatin1) {
            self.manualSections = MopyManualParser.parse(manualText)
        } else {
            self.manualSections = []
        }

        applyElapsedTimeDecay()

        // Start with the entrance clip (FZIPONCLP = 33) or primary idle clip (FFRACLP = 1)
        if let startClip = graph.clipsByID[33] ?? graph.clipsByID[1] ?? graph.allClips.first {
            enterClip(startClip, atFrame: startClip.frames.first ?? 1)
        }
        syncTankmateRuntimes()

        if startTimers {
            startEngine()
        }
    }

    func startEngine() {
        stopEngine()

        // Calm, natural Parrot Fish cadence (~11.5 fps); Metal smoothly blends frames at 60 FPS!
        animationTimer = Timer.scheduledTimer(withTimeInterval: Self.baseFrameInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.stepAnimation()
            }
        }

        // 1 Hz life/simulation & persistence tick
        simTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.stepSimulation()
            }
        }

        updateBubbleAudio()
    }

    func stopEngine() {
        animationTimer?.invalidate()
        animationTimer = nil
        simTimer?.invalidate()
        simTimer = nil
        audioPlayer?.stop()
    }

    // MARK: - Tamagotchi Care Actions

    /// Interactive feeding: flakes float slowly down while MOPy actively swims over to eat each bite!
    func feedRegular() {
        guard state.health > 0.01 else {
            statusBanner = "\(state.fishName) needs to be revived in Settings first."
            return
        }
        state.isSleeping = false
        spawnFlakes(isHeartFood: false)
        pendingFeedRequest = true
        desiredGoalClipID = 15 // FFEDCLP — smoothly routes via exact bridge frames!
        loopRemaining = 1

        // Immediate gentle appetite kick + remaining fullness gained bite-by-bite as MOPy eats flakes!
        state.hunger = min(1.0, state.hunger + 0.35)
        state.happiness = min(1.0, state.happiness + 0.10)
        state.health = min(1.0, state.health + 0.10)
        state.energy = max(0.0, state.energy - 0.08) // Slight post-meal drowsiness (like Tamagotchi feedTime)
        state.lastFedDate = Date()
        state.lastInteractionDate = Date()
        recentRapidClicks = 0
        statusBanner = "Dropped flakes! Watch \(state.fishName) swim up to eat."
        saveState()
    }

    func feedHeartFood() {
        guard hasHeartFood else {
            statusBanner = "Out of Heart Food! Buy a 5-pack in the Aquarium Store."
            return
        }
        guard state.health > 0.01 else { return }
        if !state.unlockAllAccessories && state.heartFoodCount > 0 {
            state.heartFoodCount -= 1
        }
        state.isSleeping = false
        spawnFlakes(isHeartFood: true)
        spawnHearts(count: 6)
        pendingFeedRequest = true
        desiredGoalClipID = 25 // FTRHCLP — joyful trick sequence via bridge frames!
        loopRemaining = 1
        state.hunger = 1.0
        state.happiness = 1.0
        state.health = 1.0
        state.energy = max(0.0, state.energy - 0.10)
        state.points += 35
        state.lastFedDate = Date()
        state.lastInteractionDate = Date()
        recentRapidClicks = 0
        statusBanner = "\(state.fishName) loves Special Heart Food! (+35 pts)"
        saveState()
    }

    /// Tamagotchi `playTime()`: maxes happiness, uses a bit of food & energy, earns MOPy points, triggers joyful swim!
    func playWithFish() {
        guard state.health > 0.01 else {
            statusBanner = "\(state.fishName) needs to be revived first."
            return
        }
        if state.energy < 0.12 {
            statusBanner = "\(state.fishName) is too tired to play — let him take a nap!"
            return
        }
        state.isSleeping = false
        state.happiness = 1.0
        state.hunger = max(0.0, state.hunger - 0.10)
        state.energy = max(0.0, state.energy - 0.12)
        state.points += 40
        state.lastInteractionDate = Date()
        recentRapidClicks = 0
        pendingPlayInteract = true
        desiredGoalClipID = 25 // FTRHCLP joyful swim trick!
        loopRemaining = 1
        spawnHearts(count: 5)
        swimTargetOffset = CGSize(width: CGFloat.random(in: -75...75), height: CGFloat.random(in: -45...35))
        manualDriftExpiresAt = Date().addingTimeInterval(3.5)
        statusBanner = "Played chase with \(state.fishName)! Mood 100% (+40 pts)"
        saveState()
    }

    /// Tamagotchi `napTime()` toggle: turns off tank lights and gently restores Energy to 100%.
    func toggleSleep() {
        guard state.health > 0.01 else { return }
        if state.isSleeping {
            state.isSleeping = false
            statusBanner = "\(state.fishName) woke up refreshed! (Energy \(Int(state.energy * 100))%)"
        } else {
            state.isSleeping = true
            desiredGoalClipID = 1 // Calm idle hover loop while resting
            loopRemaining = 1
            statusBanner = "Lights dimmed — \(state.fishName) is taking a peaceful nap..."
        }
        state.lastInteractionDate = Date()
        saveState()
    }

    /// Instant full nap matching Tamagotchi `napTime()` (100% Energy, -5% Happiness).
    func takeFullNap() {
        guard state.health > 0.01 else { return }
        state.isSleeping = false
        state.energy = 1.0
        state.happiness = max(0.0, state.happiness - 0.05)
        state.points += 20
        state.lastInteractionDate = Date()
        statusBanner = "\(state.fishName) had a full nap and is 100% rested! (+20 pts)"
        saveState()
    }

    /// Tamagotchi `nextHour()`: advances virtual pet clock by +1 hour with stat progression & status report.
    func advanceOneHour() {
        guard state.health > 0.01 else { return }
        state.hoursLived += 1

        if state.isSleeping {
            // Sleeping through the hour finishes the nap!
            state.energy = 1.0
            state.hunger = max(0.0, state.hunger - 0.15)
            state.happiness = max(0.0, state.happiness - 0.05)
            state.isSleeping = false
        } else {
            // Exact Tamagotchi hourly cadence (-25% Food, -25% Energy, -25% Happiness)
            state.hunger = max(0.0, state.hunger - 0.25)
            state.energy = max(0.0, state.energy - 0.25)
            state.happiness = max(0.0, state.happiness - 0.25)
        }

        state.cleanliness = max(0.0, state.cleanliness - 0.10)

        // Health reacts if severely neglected
        if state.hunger <= 0.05 || state.cleanliness <= 0.15 {
            state.health = max(0.0, state.health - 0.20)
        } else if state.hunger >= 0.40 && state.happiness >= 0.40 && state.cleanliness >= 0.50 {
            state.health = min(1.0, state.health + 0.08)
            state.points += 50
        }

        if let firstAlert = statusAlerts.first {
            statusBanner = "Hour \(state.hoursLived) Status Report: \(firstAlert)"
        } else {
            statusBanner = "Hour \(state.hoursLived) reached! \(state.fishName) is thriving (+50 pts)."
        }
        state.lastInteractionDate = Date()
        saveState()
    }

    func useMedicine() {
        guard state.health > 0.01 else {
            bringFishToLife()
            return
        }
        guard state.unlockAllAccessories || state.medicineCount > 0 else {
            statusBanner = "Out of Fish Vitamins! Grab a pack in the Aquarium Store."
            return
        }
        if !state.unlockAllAccessories {
            state.medicineCount -= 1
        }
        state.health = 1.0
        state.energy = min(1.0, state.energy + 0.25)
        state.happiness = min(1.0, state.happiness + 0.10)
        state.points += 25
        spawnHearts(count: 4)
        statusBanner = "Gave \(state.fishName) Fish Vitamins — Health 100%! (+25 pts)"
        saveState()
    }

    func cleanTank() {
        guard state.unlockAllAccessories || state.waterCleanerCount > 0 else {
            statusBanner = "Out of Water Purifiers! Buy more in the Aquarium Store."
            return
        }
        if !state.unlockAllAccessories {
            state.waterCleanerCount -= 1
        }
        state.cleanliness = 1.0
        state.happiness = min(1.0, state.happiness + 0.15)
        state.health = min(1.0, state.health + 0.10)
        state.points += 25
        statusBanner = "Tank sparkling clean! \(state.fishName) loves the fresh water (+25 pts)."
        saveState()
    }

    // MARK: - Aquarium Store

    @discardableResult
    func buyStoreItem(_ item: StoreItem) -> Bool {
        if !item.isConsumable && state.ownedItems.contains(item.id) {
            state.equippedItems.insert(item.id)
            statusBanner = "\(item.name) is already owned and placed in your tank!"
            updateBubbleAudio()
            saveState()
            return true
        }

        guard state.points >= item.price else {
            let needed = item.price - state.points
            statusBanner = "Need \(needed) more MOPy points for \(item.name) — feed & play to earn points!"
            return false
        }

        state.points -= item.price

        if item.isConsumable {
            switch item.id {
            case "heartFood": state.heartFoodCount += item.packQuantity
            case "medicine": state.medicineCount += item.packQuantity
            case "cleaner": state.waterCleanerCount += item.packQuantity
            default: break
            }
            statusBanner = "Purchased \(item.name)! Ready to use."
        } else {
            state.ownedItems.insert(item.id)
            state.equippedItems.insert(item.id)
            spawnHearts(count: 4)
            statusBanner = "Bought & placed \(item.name) in your aquarium!"
            updateBubbleAudio()
        }

        saveState()
        return true
    }

    func toggleEquipItem(_ itemID: String) {
        guard state.unlockAllAccessories || state.ownedItems.contains(itemID) else { return }
        if state.equippedItems.contains(itemID) {
            state.equippedItems.remove(itemID)
        } else {
            state.equippedItems.insert(itemID)
        }
        updateBubbleAudio()
        saveState()
    }

    // MARK: - Multi-Pet Adoption & Save/Load (Tamagotchi Play Land Roster)

    func adoptNewFish(name: String, personality: FishPersonality, colorPreset: FishColorPreset = .classicCoral) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmed.isEmpty ? "MOPy" : trimmed
        syncCurrentIntoRoster()

        let newFish = PersistedMopyState(
            id: UUID(),
            fishName: finalName,
            personality: personality,
            fishHueDegrees: colorPreset.hueDegrees,
            fishSaturation: colorPreset.saturationScale,
            renderMode: state.renderMode,
            tankmates: state.tankmates,
            points: max(500, state.points), // Keep your hard-earned aquarium points & decor!
            hunger: personality.startingHunger,
            energy: personality.startingEnergy,
            happiness: personality.startingHappiness,
            health: 1.0,
            cleanliness: 1.0,
            hoursLived: 0,
            isSleeping: false,
            temperatureF: 73.0,
            soundEnabled: state.soundEnabled,
            unlockAllAccessories: state.unlockAllAccessories,
            metalCausticsEnabled: state.metalCausticsEnabled,
            ownedItems: state.ownedItems,
            equippedItems: state.equippedItems,
            heartFoodCount: max(2, state.heartFoodCount),
            medicineCount: max(1, state.medicineCount),
            waterCleanerCount: max(1, state.waterCleanerCount)
        )
        state = newFish
        savedPets.insert(newFish, at: 0)
        flakes.removeAll()
        spawnHearts(count: 5)
        if let startClip = graph.clipsByID[33] ?? graph.clipsByID[1] {
            enterClip(startClip, atFrame: startClip.frames.first ?? 1)
        }
        statusBanner = "Adopted \(finalName) (\(personality.rawValue))! Welcome to the tank!"
        saveState()
    }

    func switchToFish(id: UUID) {
        guard id != state.id, let target = savedPets.first(where: { $0.id == id }) else { return }
        syncCurrentIntoRoster()
        state = target
        flakes.removeAll()
        syncTankmateRuntimes()
        statusBanner = "Welcome back, \(state.fishName)! (Hour \(state.hoursLived))"
        updateBubbleAudio()
        saveState()
    }

    func deleteSavedFish(id: UUID) {
        guard id != state.id else { return }
        savedPets.removeAll { $0.id == id }
        saveState()
    }

    // MARK: - Fish Color Morphs, Tankmates & 4K Render Mode

    func applyColorPreset(_ preset: FishColorPreset) {
        state.fishHueDegrees = preset.hueDegrees
        state.fishSaturation = preset.saturationScale
        statusBanner = "\(state.fishName) shimmered into \(preset.rawValue)!"
        saveState()
    }

    func setFishColor(hueDegrees: Double, saturation: Double) {
        state.fishHueDegrees = hueDegrees.truncatingRemainder(dividingBy: 360.0)
        if state.fishHueDegrees < 0 { state.fishHueDegrees += 360.0 }
        state.fishSaturation = max(0.05, min(1.5, saturation))
        saveState()
    }

    func setRenderMode(_ mode: FishRenderMode) {
        state.renderMode = mode
        statusBanner = mode == .blender3D4K
            ? "Switched to Live 4K 3D Blender Fish mode!"
            : "Switched to 4K Metal Super-Resolution Photo Fish mode!"
        saveState()
    }

    func toggleRenderMode() {
        setRenderMode(state.renderMode == .classic4KMetal ? .blender3D4K : .classic4KMetal)
    }

    @discardableResult
    func addTankmate(name: String, preset: FishColorPreset, scale: Double = 0.72) -> TankmateFish? {
        guard state.tankmates.count < 5 else {
            statusBanner = "Your aquarium already has a full school of 6 fish!"
            return nil
        }
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = cleanName.isEmpty ? "\(preset.rawValue.components(separatedBy: " ").first ?? "Buddy") \(state.tankmates.count + 1)" : cleanName
        let depth: Double = state.tankmates.count % 2 == 0 ? -0.55 : 0.45
        let mate = TankmateFish(
            name: finalName,
            hueDegrees: preset.hueDegrees,
            saturationScale: preset.saturationScale,
            scale: max(0.50, min(0.95, scale)),
            depthLayer: depth
        )
        state.tankmates.append(mate)
        syncTankmateRuntimes()
        spawnHearts(count: 4)
        statusBanner = "\(finalName) (\(preset.rawValue)) joined \(state.fishName)'s tank!"
        saveState()
        return mate
    }

    func updateTankmateColor(id: UUID, hueDegrees: Double, saturation: Double) {
        guard let idx = state.tankmates.firstIndex(where: { $0.id == id }) else { return }
        state.tankmates[idx].hueDegrees = hueDegrees
        state.tankmates[idx].saturationScale = max(0.05, min(1.5, saturation))
        saveState()
    }

    func removeTankmate(id: UUID) {
        guard let idx = state.tankmates.firstIndex(where: { $0.id == id }) else { return }
        let removed = state.tankmates.remove(at: idx)
        tankmateRuntimes.removeValue(forKey: id)
        statusBanner = "\(removed.name) swam off to another reef."
        saveState()
    }

    private func syncTankmateRuntimes() {
        let activeIDs = Set(state.tankmates.map(\.id))
        tankmateRuntimes = tankmateRuntimes.filter { activeIDs.contains($0.key) }

        let starterClips = [1, 3, 12, 14, 27].compactMap { graph.clipsByID[$0] }
        let fallbackClip = graph.clipsByID[1] ?? graph.allClips.first

        for (i, mate) in state.tankmates.enumerated() where tankmateRuntimes[mate.id] == nil {
            let clip = starterClips.isEmpty ? fallbackClip : starterClips[i % starterClips.count]
            let frameNum = clip?.frames.first ?? 1
            let img = loadFrameImage(number: frameNum)
            let sideSign: CGFloat = (i % 2 == 0) ? -1.0 : 1.0
            let initOffset = CGSize(
                width: sideSign * CGFloat(95 + (i % 3) * 32),
                height: CGFloat(-45 + (i % 3) * 42)
            )
            tankmateRuntimes[mate.id] = TankmateRuntime(
                clip: clip,
                frameCursor: 0,
                loopRemaining: Int.random(in: 1...3),
                currentFrameNumber: frameNum,
                previousFrameNumber: frameNum,
                currentFrameImage: img,
                previousFrameImage: img,
                lastFrameTimestamp: CACurrentMediaTime(),
                offset: initOffset,
                targetOffset: initOffset,
                swimPhase: Double(i + 1) * 1.9
            )
        }
    }

    private func stepTankmates(t: CFTimeInterval) {
        guard !state.tankmates.isEmpty else { return }
        syncTankmateRuntimes()

        for (i, mate) in state.tankmates.enumerated() {
            guard var rt = tankmateRuntimes[mate.id] else { continue }

            let normX = 0.5 + rt.offset.width / 460.0
            let normY = 0.5 + rt.offset.height / 360.0

            // Chase food flakes alongside MOPy!
            var easing: CGFloat = 0.032
            if state.isSleeping {
                rt.targetOffset = CGSize(
                    width: CGFloat(sin(t * 0.16 + rt.swimPhase) * 30.0 + (i % 2 == 0 ? -95.0 : 95.0)),
                    height: CGFloat(42.0 + cos(t * 0.20 + rt.swimPhase) * 8.0)
                )
                easing = 0.02
            } else if !flakes.isEmpty {
                let targetFlake = flakes[i % flakes.count]
                let tx = max(-175.0, min(175.0, (targetFlake.x - 0.5) * 440.0))
                let ty = max(-130.0, min(110.0, (targetFlake.y - 0.48) * 340.0))
                rt.targetOffset = CGSize(width: tx, height: ty)
                easing = 0.065

                // Tankmates can nibble flakes too!
                if let biteIdx = flakes.firstIndex(where: { hypot($0.x - normX, $0.y - normY) < 0.115 }) {
                    let eaten = flakes.remove(at: biteIdx)
                    state.points += eaten.isHeartFood ? 15 : 8
                    hearts.append(FloatingHeart(x: eaten.x, y: eaten.y, opacity: 0.85))
                }
            } else {
                let baseX: Double = (i % 2 == 0 ? -105.0 : 105.0)
                let baseY: Double = Double(-35 + (i % 3) * 35)
                rt.targetOffset = CGSize(
                    width: CGFloat(baseX + sin(t * (0.28 + Double(i) * 0.05) + rt.swimPhase) * 58.0),
                    height: CGFloat(baseY + cos(t * (0.24 + Double(i) * 0.04) + rt.swimPhase) * 34.0)
                )
            }

            rt.offset.width += (rt.targetOffset.width - rt.offset.width) * easing
            rt.offset.height += (rt.targetOffset.height - rt.offset.height) * easing

            // Advance companion fish's REALsync animation seamlessly
            if let clip = rt.clip, !clip.frames.isEmpty {
                let frameNum = clip.frames[rt.frameCursor]
                if frameNum != rt.currentFrameNumber {
                    rt.previousFrameNumber = rt.currentFrameNumber
                    rt.previousFrameImage = rt.currentFrameImage
                    rt.currentFrameNumber = frameNum
                    rt.currentFrameImage = loadFrameImage(number: frameNum)
                    rt.lastFrameTimestamp = CACurrentMediaTime()
                }
                let exitMatches = clip.links.filter { $0.exitFrame == frameNum }
                if rt.loopRemaining <= 1, let pick = exitMatches.randomElement(),
                   let nextClip = graph.clipsByID[pick.targetClipID] {
                    rt.clip = nextClip
                    rt.loopRemaining = Int.random(in: 1...3)
                    if let idx = nextClip.frames.firstIndex(of: pick.entryFrame) {
                        rt.frameCursor = (pick.entryFrame == frameNum && idx + 1 < nextClip.frames.count) ? idx + 1 : idx
                    } else {
                        rt.frameCursor = 0
                    }
                } else {
                    rt.frameCursor += 1
                    if rt.frameCursor >= clip.frames.count {
                        if rt.loopRemaining > 1 { rt.loopRemaining -= 1 }
                        rt.frameCursor = (clip.frames.count > 1 && clip.frames.first == clip.frames.last) ? 1 : 0
                    }
                }
            }

            tankmateRuntimes[mate.id] = rt
        }
    }

    // MARK: - Tank Interaction, Temperature & Settings

    func handleTankClick(normalizedPoint: CGPoint) {
        guard state.health > 0.01 else { return }
        if state.isSleeping {
            state.isSleeping = false
            statusBanner = "You gently woke \(state.fishName) up!"
            saveState()
            return
        }

        let now = Date()
        let delta = now.timeIntervalSince(lastClickTime)
        lastClickTime = now
        state.lastInteractionDate = now

        let fishCenterX = 0.5 + fishOffset.width / 460.0
        let fishCenterY = 0.5 + fishOffset.height / 360.0
        let dist = hypot(normalizedPoint.x - fishCenterX, normalizedPoint.y - fishCenterY)

        if dist < 0.16 {
            if delta < 1.2 {
                recentRapidClicks += 1
            } else {
                recentRapidClicks = 1
            }
            pendingStartle = true
            desiredGoalClipID = 21 // FFRLCLP dart away via bridge frames
            loopRemaining = 1
            if recentRapidClicks >= 4 {
                state.happiness = max(0.0, state.happiness - 0.12)
                statusBanner = "Easy! Rapid clicking agitates \(state.fishName) (SFA)."
            } else {
                statusBanner = "Oops — you startled \(state.fishName)!"
            }
            swimTargetOffset = CGSize(
                width: (normalizedPoint.x < fishCenterX ? 55 : -55),
                height: CGFloat.random(in: -30...25)
            )
            manualDriftExpiresAt = now.addingTimeInterval(4.5)
        } else {
            recentRapidClicks = max(0, recentRapidClicks - 1)
            pendingPlayInteract = true
            state.happiness = min(1.0, state.happiness + 0.06)
            state.points += 5
            let dx = (normalizedPoint.x - 0.5) * 140.0
            let dy = (normalizedPoint.y - 0.5) * 95.0
            swimTargetOffset = CGSize(width: max(-85, min(85, dx)), height: max(-55, min(55, dy)))
            manualDriftExpiresAt = now.addingTimeInterval(4.5)
            statusBanner = "\(state.fishName) glides over to play! (+5 pts)"
        }
        saveState()
    }

    func adjustTemperature(delta: Double) {
        state.temperatureF = max(60.0, min(85.0, state.temperatureF + delta))
        if state.temperatureF >= 70.0 && state.temperatureF <= 75.0 {
            statusBanner = String(format: "Water temp %.0f°F — ideal for a Parrot Fish!", state.temperatureF)
        } else if state.temperatureF < 70.0 {
            statusBanner = String(format: "Water temp %.0f°F — a bit chilly (ideal 70–75°F).", state.temperatureF)
        } else {
            statusBanner = String(format: "Water temp %.0f°F — getting warm (ideal 70–75°F).", state.temperatureF)
        }
        saveState()
    }

    func earnMopyPoints(_ amount: Int = 200) {
        let prevPlant = hasPlant
        let prevBubbles = hasBubbles
        let prevThermo = hasThermometer
        let prevHeart = hasHeartFood

        state.points += amount
        var unlocked: [String] = []
        if !prevPlant && hasPlant {
            state.ownedItems.insert("plant")
            state.equippedItems.insert("plant")
            unlocked.append("Rock & Plant")
        }
        if !prevBubbles && hasBubbles {
            state.ownedItems.insert("bubbles")
            state.equippedItems.insert("bubbles")
            unlocked.append("Air Bubbles & Sound")
        }
        if !prevThermo && hasThermometer {
            state.ownedItems.insert("thermometer")
            state.equippedItems.insert("thermometer")
            unlocked.append("Thermometer & Heater")
        }
        if !prevHeart && hasHeartFood { unlocked.append("Special Heart Food") }

        if !unlocked.isEmpty {
            statusBanner = "Unlocked: \(unlocked.joined(separator: ", "))!"
            spawnHearts(count: 4)
        } else {
            statusBanner = "Earned +\(amount) MOPy points! (Total: \(state.points)) — visit the Store!"
        }
        updateBubbleAudio()
        saveState()
    }

    func toggleSound() {
        state.soundEnabled.toggle()
        updateBubbleAudio()
        saveState()
    }

    func toggleUnlockAll(_ enabled: Bool) {
        state.unlockAllAccessories = enabled
        if enabled {
            // Auto-equip all 5 tank decorations so every accessory visibly appears right away!
            state.equippedItems.formUnion(StoreItem.allDecorIDs)
            statusBanner = "All tank accessories unlocked & placed! (Plant, Bubbles, Thermo, Shell, Chest & Hearts)"
        } else {
            statusBanner = "Returned to Store & MOPy Points progression."
        }
        updateBubbleAudio()
        saveState()
    }

    func toggleMetalCaustics(_ enabled: Bool) {
        state.metalCausticsEnabled = enabled
        saveState()
    }

    func bringFishToLife() {
        state.health = 1.0
        state.hunger = 0.85
        state.energy = 0.85
        state.happiness = 0.80
        state.cleanliness = 1.0
        state.isSleeping = false
        state.temperatureF = 73.0
        state.lastFedDate = Date()
        state.lastInteractionDate = Date()
        recentRapidClicks = 0
        statusBanner = "\(state.fishName) is healthy and swimming happily again!"
        if let startClip = graph.clipsByID[33] ?? graph.clipsByID[1] {
            enterClip(startClip, atFrame: startClip.frames.first ?? 1)
        }
        saveState()
    }

    // MARK: - REALsync Animation & Simulation

    func stepAnimation() {
        tickCount += 1

        // When sluggish/cold or peacefully sleeping, glide at half cadence
        if (mood == .sluggish || state.isSleeping) && tickCount % 2 == 0 {
            return
        }

        // Advance bubbles sprite (BUB1..BUB8)
        if hasBubbles && tickCount % 2 == 0 {
            bubbleFrameIndex = (bubbleFrameIndex % 8) + 1
        }

        // Current fish center in normalized tank coordinates (0...1)
        let fishNormX = 0.5 + fishOffset.width / 460.0
        let fishNormY = 0.5 + fishOffset.height / 360.0

        // Animate slowly sinking food flakes + active bite detection!
        if !flakes.isEmpty {
            var eatenIndices: [Int] = []
            for i in flakes.indices {
                flakes[i].age += 1
                // Gentle, realistic underwater flake drift (stays afloat ~10 seconds so MOPy can chase & eat!)
                let sinkRate: CGFloat = flakes[i].age < 18 ? 0.0012 : 0.0028
                flakes[i].y += sinkRate
                flakes[i].x += sin(Double(tickCount) * 0.18 + Double(i) * 1.1) * 0.0016 + flakes[i].drift * 0.45

                if state.health > 0.01 && !state.isSleeping {
                    let distToMouth = hypot(flakes[i].x - fishNormX, flakes[i].y - (fishNormY - 0.03))
                    if distToMouth < 0.135 {
                        eatenIndices.append(i)
                    }
                }
            }

            if !eatenIndices.isEmpty {
                for idx in eatenIndices.reversed() {
                    let eaten = flakes.remove(at: idx)
                    state.hunger = min(1.0, state.hunger + (eaten.isHeartFood ? 0.16 : 0.10))
                    state.happiness = min(1.0, state.happiness + (eaten.isHeartFood ? 0.08 : 0.03))
                    state.energy = max(0.0, state.energy - 0.015)
                    state.points += eaten.isHeartFood ? 20 : 12
                    hearts.append(FloatingHeart(x: eaten.x, y: eaten.y, opacity: 0.95))
                }
                if flakes.isEmpty {
                    statusBanner = "\(state.fishName) ate all the food! Full & happy."
                    saveState()
                }
            }
            flakes.removeAll { $0.y > 0.92 }
        }

        // Animate floating hearts
        if !hearts.isEmpty {
            for i in hearts.indices {
                hearts[i].y -= 0.014
                hearts[i].opacity = max(0, hearts[i].opacity - 0.022)
            }
            hearts.removeAll { $0.opacity <= 0.02 || $0.y < 0.05 }
        }

        // Smooth, organic underwater swimming & active food-chasing steering
        let t = CACurrentMediaTime() - startTime
        var easing: CGFloat = 0.035

        if state.health <= 0.01 {
            swimTargetOffset = CGSize(width: 0, height: -110)
        } else if state.isSleeping {
            // Calm low moonlight hover
            swimTargetOffset = CGSize(
                width: sin(t * 0.18) * 12.0,
                height: 36.0 + cos(t * 0.22) * 6.0
            )
            easing = 0.02
        } else if !flakes.isEmpty {
            // Actively steer toward the nearest delicious food flake!
            let targetFlake = flakes.min(by: {
                hypot($0.x - fishNormX, $0.y - fishNormY) < hypot($1.x - fishNormX, $1.y - fishNormY)
            })!
            let tx = max(-155.0, min(155.0, (targetFlake.x - 0.5) * 440.0))
            let ty = max(-125.0, min(105.0, (targetFlake.y - 0.47) * 340.0))
            swimTargetOffset = CGSize(width: tx, height: ty)
            easing = 0.075
        } else if Date() > manualDriftExpiresAt {
            swimTargetOffset = CGSize(
                width: sin(t * 0.36) * 28.0 + sin(t * 0.17) * 14.0,
                height: cos(t * 0.28) * 16.0 + sin(t * 0.51) * 6.0
            )
        }

        fishOffset.width += (swimTargetOffset.width - fishOffset.width) * easing
        fishOffset.height += (swimTargetOffset.height - fishOffset.height) * easing

        // Advance all companion tankmates in the same aquarium!
        stepTankmates(t: t)

        guard let clip = currentClip, !clip.frames.isEmpty else { return }

        let frameNum = clip.frames[frameCursor]
        advanceDisplayedFrame(to: frameNum)

        // Check for an exact seamless bridge transition at this exact frame
        if loopRemaining <= 1, let chosen = chooseTransition(from: clip, atFrame: frameNum) {
            if let nextClip = graph.clipsByID[chosen.targetClipID] {
                enterClip(nextClip, atFrame: chosen.entryFrame)
                return
            }
        }

        frameCursor += 1
        if frameCursor >= clip.frames.count {
            if let chosen = chooseTransition(from: clip, atFrame: frameNum),
               let nextClip = graph.clipsByID[chosen.targetClipID] {
                enterClip(nextClip, atFrame: chosen.entryFrame)
                return
            }
            if loopRemaining > 1 {
                loopRemaining -= 1
            }
            if clip.frames.count > 1 && clip.frames.first == clip.frames.last {
                frameCursor = 1
            } else {
                frameCursor = 0
            }
        }
    }

    private func advanceDisplayedFrame(to frameNum: Int) {
        if frameNum != currentFrameNumber {
            previousFrameNumber = currentFrameNumber
            previousFrameImage = currentFrameImage
            currentFrameNumber = frameNum
            currentFrameImage = loadFrameImage(number: frameNum)
            lastFrameTimestamp = CACurrentMediaTime()
        } else if currentFrameImage == nil {
            currentFrameImage = loadFrameImage(number: frameNum)
            previousFrameImage = currentFrameImage
            lastFrameTimestamp = CACurrentMediaTime()
        }
    }

    private func enterClip(_ clip: MopyClip, atFrame entryFrame: Int) {
        currentClip = clip
        currentClipName = clip.name
        if desiredGoalClipID == clip.id {
            desiredGoalClipID = nil
        }

        if desiredGoalClipID != nil {
            loopRemaining = 1
        } else {
            let cappedMin = max(1, min(min(clip.minLoops, clip.maxLoops), 3))
            let cappedMax = max(cappedMin, min(max(clip.minLoops, clip.maxLoops), 4))
            loopRemaining = Int.random(in: cappedMin...cappedMax)
        }

        if let idx = clip.frames.firstIndex(of: entryFrame) {
            if entryFrame == currentFrameNumber && idx + 1 < clip.frames.count {
                frameCursor = idx + 1
            } else {
                frameCursor = idx
            }
        } else {
            frameCursor = 0
        }

        if !clip.frames.isEmpty {
            advanceDisplayedFrame(to: clip.frames[frameCursor])
        }
    }

    private func chooseTransition(from clip: MopyClip, atFrame frameNum: Int) -> MopyLink? {
        let exitMatches = clip.links.filter { $0.exitFrame == frameNum }
        guard !exitMatches.isEmpty else { return nil }

        // 1. Follow exact shortest pose-matched bridge path when routing toward a goal clip
        if let goalID = desiredGoalClipID {
            if let direct = exitMatches.first(where: { $0.targetClipID == goalID }) {
                pendingFeedRequest = false
                pendingStartle = false
                pendingPlayInteract = false
                return direct
            }
            if let nextStep = graph.nextClipOnShortestPath(from: clip.id, to: goalID) {
                if let stepLink = exitMatches.first(where: { $0.targetClipID == nextStep }) {
                    return stepLink
                }
                return nil
            } else {
                desiredGoalClipID = nil
            }
        }

        // While sleeping, stay in calm idle hover loop (Clip 1)
        if state.isSleeping && clip.id == 1 {
            return nil
        }

        // 2. Otherwise pick naturally based on current mood & interaction flags
        let moodInt: Int
        switch mood {
        case .sulking, .startled, .sick, .deceased: moodInt = 0
        case .content, .hungry, .sluggish, .sleepy, .sleeping: moodInt = 1
        case .happy, .playful: moodInt = 2
        }

        let matching = exitMatches.filter {
            $0.matches(
                feedActive: pendingFeedRequest,
                moodState: moodInt,
                leftClicked: pendingStartle,
                rightClicked: pendingPlayInteract
            )
        }

        let pick = (matching.isEmpty ? exitMatches : matching).randomElement()
        if pick != nil {
            pendingFeedRequest = false
            pendingStartle = false
            pendingPlayInteract = false
        }
        return pick
    }

    private func stepSimulation() {
        guard state.health > 0.01 else { return }

        if state.isSleeping {
            // Peaceful nap recharges energy smoothly (~6% per second -> full rest in ~15 seconds)
            state.energy = min(1.0, state.energy + 0.06)
            if state.energy >= 0.999 {
                state.energy = 1.0
                state.happiness = max(0.0, state.happiness - 0.05)
                state.isSleeping = false
                state.points += 20
                statusBanner = "\(state.fishName) finished napping and is 100% rested! (+20 pts)"
                saveState()
            }
        } else {
            // Gentle real-time virtual pet vitals drift
            state.hunger = max(0.0, state.hunger - 0.00045)
            state.energy = max(0.0, state.energy - 0.00035)
            state.cleanliness = max(0.0, state.cleanliness - 0.00018)
        }

        if state.temperatureF > 66.0 && tickCount % 90 == 0 {
            state.temperatureF = max(66.0, state.temperatureF - 0.2)
        }
        if recentRapidClicks > 0 && Date().timeIntervalSince(lastClickTime) > 5.0 {
            recentRapidClicks = max(0, recentRapidClicks - 1)
        }
        // Gradual passive MOPy points reward for active pet care
        if tickCount % 20 == 0 {
            state.points += 5
            updateBubbleAudio()
            saveState()
        }
    }

    private func applyElapsedTimeDecay() {
        let daysSinceFed = Date().timeIntervalSince(state.lastFedDate) / 86400.0
        if daysSinceFed > 0.25 {
            state.hunger = max(0.0, state.hunger - min(0.8, daysSinceFed * 0.16))
        }
        if daysSinceFed > 5.0 {
            state.happiness = max(0.1, state.happiness - 0.3)
        }
        if daysSinceFed > 10.0 {
            state.health = max(0.2, state.health - 0.4)
        }
        if daysSinceFed > 14.0 {
            state.health = 0.0
        }
    }

    // MARK: - Assets & Audio

    func loadFrameImage(number: Int) -> NSImage? {
        let key = NSNumber(value: number)
        if let cached = frameCache.object(forKey: key) {
            return cached
        }
        let name = String(format: "frame_%04d", number)
        guard let url = Self.locateResource(name, ext: "jpg", subdir: "frames", in: resourceBundle),
              let img = NSImage(contentsOf: url) else {
            return nil
        }
        frameCache.setObject(img, forKey: key)
        return img
    }

    func loadSprite(named name: String) -> NSImage? {
        guard let url = Self.locateResource(name, ext: "png", subdir: "sprites", in: resourceBundle) else {
            return nil
        }
        return NSImage(contentsOf: url)
    }

    private func updateBubbleAudio() {
        guard state.soundEnabled && hasBubbles && state.health > 0.01 else {
            audioPlayer?.stop()
            return
        }
        if audioPlayer == nil,
           let wavURL = Self.locateResource("bubbles", ext: "wav", in: resourceBundle),
           let player = try? AVAudioPlayer(contentsOf: wavURL) {
            player.numberOfLoops = -1
            player.volume = 0.22
            audioPlayer = player
        }
        if audioPlayer?.isPlaying == false {
            audioPlayer?.play()
        }
    }

    private func spawnFlakes(isHeartFood: Bool) {
        let count = isHeartFood ? 7 : 8
        for i in 0..<count {
            let spreadX = 0.28 + (CGFloat(i) / CGFloat(max(1, count - 1))) * 0.44 + CGFloat.random(in: -0.04...0.04)
            flakes.append(FoodFlake(
                x: max(0.16, min(0.84, spreadX)),
                y: CGFloat.random(in: 0.08...0.16),
                drift: CGFloat.random(in: -0.0015...0.0015),
                size: CGFloat.random(in: 8...13),
                isHeartFood: isHeartFood
            ))
        }
    }

    private func spawnHearts(count: Int) {
        for _ in 0..<count {
            hearts.append(FloatingHeart(
                x: CGFloat.random(in: 0.35...0.65),
                y: CGFloat.random(in: 0.35...0.60),
                opacity: 1.0
            ))
        }
    }

    private func syncCurrentIntoRoster() {
        if let idx = savedPets.firstIndex(where: { $0.id == state.id }) {
            savedPets[idx] = state
        } else {
            savedPets.insert(state, at: 0)
        }
    }

    func saveState() {
        syncCurrentIntoRoster()
        if let data = try? JSONEncoder().encode(state) {
            UserDefaults.standard.set(data, forKey: defaultsKey)
        }
        if let rosterData = try? JSONEncoder().encode(savedPets) {
            UserDefaults.standard.set(rosterData, forKey: rosterDefaultsKey)
        }
    }

    private static func locateResource(_ name: String, ext: String, subdir: String? = nil, in bundle: Bundle) -> URL? {
        if let subdir, let url = bundle.url(forResource: name, withExtension: ext, subdirectory: subdir) {
            return url
        }
        if let url = bundle.url(forResource: name, withExtension: ext) {
            return url
        }
        if let subdir, let resURL = bundle.resourceURL {
            let direct = resURL.appendingPathComponent(subdir).appendingPathComponent("\(name).\(ext)")
            if FileManager.default.fileExists(atPath: direct.path) {
                return direct
            }
        }
        return nil
    }
}
