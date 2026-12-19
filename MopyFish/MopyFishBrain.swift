import AppKit
import AVFoundation
import Foundation
import Metal
import SwiftUI

enum MopyMetadata {
    static let appName = "MOPy Fish"
    static let version = "1.0.0"
    static let developerName = "Brandon McClain"
    static let developerEmail = "m4573rn3rd@gmail.com"
    static let repositoryURL = "https://github.com/m4573rn3rd-sketch/mopy-fish-mac"
    static let copyright = "Copyright © 2026 Brandon McClain (m4573rn3rd@gmail.com)"
}

enum MopyMood: String, CaseIterable {
    case happy = "Happy"
    case playful = "Playful"
    case content = "Content"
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
        case .hungry: return .orange
        case .sulking: return .purple
        case .startled: return .yellow
        case .sluggish: return .blue
        case .sick, .deceased: return .red
        }
    }
}

struct FoodFlake: Identifiable {
    let id = UUID()
    var x: CGFloat   // normalized 0...1
    var y: CGFloat   // normalized 0...1
    var drift: CGFloat
    var size: CGFloat
    var isHeartFood: Bool
}

struct FloatingHeart: Identifiable {
    let id = UUID()
    var x: CGFloat
    var y: CGFloat
    var opacity: Double
}

struct PersistedMopyState: Codable {
    var fishName: String = "MOPy"
    var points: Int = 850
    var hunger: Double = 0.85        // 1.0 = full, 0.0 = starving
    var happiness: Double = 0.80     // 1.0 = ecstatic, 0.0 = SFA/sulking
    var health: Double = 1.0         // 1.0 = healthy, 0.0 = deceased
    var temperatureF: Double = 73.0  // ideal 70..75 F
    var soundEnabled: Bool = true
    var unlockAllAccessories: Bool = false
    var metalCausticsEnabled: Bool = true
    var lastInteractionDate: Date = Date()
    var lastFedDate: Date = Date()
    var recentGoodDays: Int = 1

    init(
        fishName: String = "MOPy",
        points: Int = 850,
        hunger: Double = 0.85,
        happiness: Double = 0.80,
        health: Double = 1.0,
        temperatureF: Double = 73.0,
        soundEnabled: Bool = true,
        unlockAllAccessories: Bool = false,
        metalCausticsEnabled: Bool = true,
        lastInteractionDate: Date = Date(),
        lastFedDate: Date = Date(),
        recentGoodDays: Int = 1
    ) {
        self.fishName = fishName
        self.points = points
        self.hunger = hunger
        self.happiness = happiness
        self.health = health
        self.temperatureF = temperatureF
        self.soundEnabled = soundEnabled
        self.unlockAllAccessories = unlockAllAccessories
        self.metalCausticsEnabled = metalCausticsEnabled
        self.lastInteractionDate = lastInteractionDate
        self.lastFedDate = lastFedDate
        self.recentGoodDays = recentGoodDays
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        fishName = try c.decodeIfPresent(String.self, forKey: .fishName) ?? "MOPy"
        points = try c.decodeIfPresent(Int.self, forKey: .points) ?? 850
        hunger = try c.decodeIfPresent(Double.self, forKey: .hunger) ?? 0.85
        happiness = try c.decodeIfPresent(Double.self, forKey: .happiness) ?? 0.80
        health = try c.decodeIfPresent(Double.self, forKey: .health) ?? 1.0
        temperatureF = try c.decodeIfPresent(Double.self, forKey: .temperatureF) ?? 73.0
        soundEnabled = try c.decodeIfPresent(Bool.self, forKey: .soundEnabled) ?? true
        unlockAllAccessories = try c.decodeIfPresent(Bool.self, forKey: .unlockAllAccessories) ?? false
        metalCausticsEnabled = try c.decodeIfPresent(Bool.self, forKey: .metalCausticsEnabled) ?? true
        lastInteractionDate = try c.decodeIfPresent(Date.self, forKey: .lastInteractionDate) ?? Date()
        lastFedDate = try c.decodeIfPresent(Date.self, forKey: .lastFedDate) ?? Date()
        recentGoodDays = try c.decodeIfPresent(Int.self, forKey: .recentGoodDays) ?? 1
    }
}

@MainActor
final class MopyFishBrain: ObservableObject {
    // Accessory point thresholds from original INFO1 manual
    static let plantUnlockPoints = 800
    static let bubblesUnlockPoints = 1600
    static let thermoUnlockPoints = 2400
    static let heartFoodUnlockPoints = 3200

    @Published var state: PersistedMopyState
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
    @Published var statusBanner: String = "Welcome back! Click around the tank to play or drop food."

    /// Natural video cadence (seconds per REALsync frame). Metal interpolates smoothly at 60 FPS between frames.
    static let baseFrameInterval: TimeInterval = 1.0 / 11.5

    let graph: MopyAnimationGraph
    let manualSections: [MopyManualParser.Section]
    let gpuName: String = MTLCreateSystemDefaultDevice()?.name ?? "Metal GPU"

    private let defaultsKey = "mopy_fish_mac_state_v1"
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

    var hasPlant: Bool { state.unlockAllAccessories || state.points >= Self.plantUnlockPoints }
    var hasBubbles: Bool { state.unlockAllAccessories || state.points >= Self.bubblesUnlockPoints }
    var hasThermometer: Bool { state.unlockAllAccessories || state.points >= Self.thermoUnlockPoints }
    var hasHeartFood: Bool { state.unlockAllAccessories || state.points >= Self.heartFoodUnlockPoints }

    var mood: MopyMood {
        if state.health <= 0.01 { return .deceased }
        if state.health < 0.35 { return .sick }
        if pendingStartle || recentRapidClicks >= 4 { return .startled }
        if state.temperatureF < 67.0 || state.temperatureF > 80.0 { return .sluggish }
        if state.hunger < 0.30 { return .hungry }
        if state.happiness < 0.35 { return .sulking }
        if !hearts.isEmpty || state.happiness > 0.90 { return .playful }
        if state.happiness >= 0.65 { return .happy }
        return .content
    }

    init(
        bundle: Bundle = .main,
        graphOverride: MopyAnimationGraph? = nil,
        startTimers: Bool = true
    ) {
        self.resourceBundle = bundle
        self.frameCache.countLimit = 180

        if let data = UserDefaults.standard.data(forKey: defaultsKey),
           let decoded = try? JSONDecoder().decode(PersistedMopyState.self, from: data) {
            self.state = decoded
        } else {
            self.state = PersistedMopyState()
        }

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

    // MARK: - User Actions

    func feedRegular() {
        guard state.health > 0.01 else {
            statusBanner = "\(state.fishName) needs to be revived in Settings first."
            return
        }
        spawnFlakes(isHeartFood: false)
        pendingFeedRequest = true
        desiredGoalClipID = 15 // FFEDCLP — smoothly routes via exact bridge frames!
        loopRemaining = 1
        state.hunger = min(1.0, state.hunger + 0.35)
        state.happiness = min(1.0, state.happiness + 0.12)
        state.health = min(1.0, state.health + 0.15)
        state.lastFedDate = Date()
        state.lastInteractionDate = Date()
        recentRapidClicks = 0
        statusBanner = "Fed \(state.fishName)! Swimming up to eat..."
        saveState()
    }

    func feedHeartFood() {
        guard hasHeartFood else {
            statusBanner = "Unlock Special Heart Food at \(Self.heartFoodUnlockPoints) MOPy points!"
            return
        }
        guard state.health > 0.01 else { return }
        spawnFlakes(isHeartFood: true)
        spawnHearts(count: 6)
        pendingFeedRequest = true
        desiredGoalClipID = 25 // FTRHCLP — joyful trick sequence via bridge frames!
        loopRemaining = 1
        state.hunger = min(1.0, state.hunger + 0.45)
        state.happiness = 1.0
        state.health = 1.0
        state.lastFedDate = Date()
        state.lastInteractionDate = Date()
        recentRapidClicks = 0
        statusBanner = "\(state.fishName) loves the special heart food!"
        saveState()
    }

    func handleTankClick(normalizedPoint: CGPoint) {
        guard state.health > 0.01 else { return }
        let now = Date()
        let delta = now.timeIntervalSince(lastClickTime)
        lastClickTime = now
        state.lastInteractionDate = now

        // Fish center in normalized coords (0.5, 0.5) + offset
        let fishCenterX = 0.5 + fishOffset.width / 460.0
        let fishCenterY = 0.5 + fishOffset.height / 360.0
        let dist = hypot(normalizedPoint.x - fishCenterX, normalizedPoint.y - fishCenterY)

        if dist < 0.16 {
            // Clicked directly on the fish -> startled (smoothly route to startle/dart clip)
            if delta < 1.2 {
                recentRapidClicks += 1
            } else {
                recentRapidClicks = 1
            }
            pendingStartle = true
            desiredGoalClipID = 21 // FFRLCLP dart away via bridge frames (no sudden pose teleport!)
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
            // Gentle click around the fish -> calm curiosity glide (never mirror-flip!)
            recentRapidClicks = max(0, recentRapidClicks - 1)
            pendingPlayInteract = true
            state.happiness = min(1.0, state.happiness + 0.06)
            let dx = (normalizedPoint.x - 0.5) * 120.0
            let dy = (normalizedPoint.y - 0.5) * 85.0
            swimTargetOffset = CGSize(width: max(-70, min(70, dx)), height: max(-45, min(45, dy)))
            manualDriftExpiresAt = now.addingTimeInterval(5.0)
            statusBanner = "\(state.fishName) glides over to say hi!"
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
        if !prevPlant && hasPlant { unlocked.append("Rock & Plant") }
        if !prevBubbles && hasBubbles { unlocked.append("Air Bubbles & Sound") }
        if !prevThermo && hasThermometer { unlocked.append("Thermometer & Heater") }
        if !prevHeart && hasHeartFood { unlocked.append("Special Heart Food") }

        if !unlocked.isEmpty {
            statusBanner = "Unlocked: \(unlocked.joined(separator: ", "))!"
            spawnHearts(count: 4)
        } else {
            statusBanner = "Earned +\(amount) MOPy points! (Total: \(state.points))"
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
        statusBanner = enabled
            ? "All tank accessories unlocked! (Plant, Bubbles, Thermometer & Heart Food)"
            : "Accessory unlocks returned to MOPy Points progression."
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
        state.happiness = 0.80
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

        // When sluggish/cold, skip every other frame to mimic slow real-fish movement
        if mood == .sluggish && tickCount % 2 == 0 {
            return
        }

        // Advance bubbles sprite (BUB1..BUB8)
        if hasBubbles && tickCount % 2 == 0 {
            bubbleFrameIndex = (bubbleFrameIndex % 8) + 1
        }

        // Animate falling food flakes
        if !flakes.isEmpty {
            for i in flakes.indices {
                flakes[i].y += 0.012
                flakes[i].x += sin(Double(tickCount) * 0.25 + Double(i)) * 0.002 + flakes[i].drift
            }
            flakes.removeAll { $0.y > 0.92 }
        }

        // Animate floating hearts
        if !hearts.isEmpty {
            for i in hearts.indices {
                hearts[i].y -= 0.018
                hearts[i].opacity = max(0, hearts[i].opacity - 0.025)
            }
            hearts.removeAll { $0.opacity <= 0.02 || $0.y < 0.05 }
        }

        // Smooth, organic underwater buoyancy sway (no sudden target jerks!)
        let t = CACurrentMediaTime() - startTime
        if state.health <= 0.01 {
            swimTargetOffset = CGSize(width: 0, height: -110)
        } else if Date() > manualDriftExpiresAt {
            swimTargetOffset = CGSize(
                width: sin(t * 0.36) * 26.0 + sin(t * 0.17) * 14.0,
                height: cos(t * 0.28) * 16.0 + sin(t * 0.51) * 6.0
            )
        }
        fishOffset.width += (swimTargetOffset.width - fishOffset.width) * 0.035
        fishOffset.height += (swimTargetOffset.height - fishOffset.height) * 0.035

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
            // First try an exact bridge link from the final frame
            if let chosen = chooseTransition(from: clip, atFrame: frameNum),
               let nextClip = graph.clipsByID[chosen.targetClipID] {
                enterClip(nextClip, atFrame: chosen.entryFrame)
                return
            }
            if loopRemaining > 1 {
                loopRemaining -= 1
            }
            // Seamless loop: skip duplicate endpoint frame on palindrome clips to eliminate micro-stutter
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

        // If routing toward a goal clip, don't linger in intermediate clips
        if desiredGoalClipID != nil {
            loopRemaining = 1
        } else {
            let cappedMin = max(1, min(min(clip.minLoops, clip.maxLoops), 3))
            let cappedMax = max(cappedMin, min(max(clip.minLoops, clip.maxLoops), 4))
            loopRemaining = Int.random(in: cappedMin...cappedMax)
        }

        if let idx = clip.frames.firstIndex(of: entryFrame) {
            // Advance 1 step past an identical bridge frame so we don't double-hold the seam frame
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

        // 1. If we have an active goal (e.g. Feed or Startle), follow the exact shortest pose-matched bridge path!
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
                // Wait for the exact pose-matched exitFrame leading toward our goal instead of detouring
                return nil
            } else {
                // Goal is unreachable from this clip; release goal so normal organic behavior resumes
                desiredGoalClipID = nil
            }
        }

        // 2. Otherwise pick naturally based on current mood & interaction flags
        let moodInt: Int
        switch mood {
        case .sulking, .startled, .sick, .deceased: moodInt = 0
        case .content, .hungry, .sluggish: moodInt = 1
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
        // Gentle real-time progression: slight hunger & cooling drift over long idle periods
        state.hunger = max(0.0, state.hunger - 0.00025)
        if state.temperatureF > 66.0 && tickCount % 90 == 0 {
            state.temperatureF = max(66.0, state.temperatureF - 0.2)
        }
        if recentRapidClicks > 0 && Date().timeIntervalSince(lastClickTime) > 5.0 {
            recentRapidClicks = max(0, recentRapidClicks - 1)
        }
        // Gradual passive MOPy points reward just like the original timed unlock progression
        if tickCount % 20 == 0 && state.health > 0.01 {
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
        let count = isHeartFood ? 8 : 10
        for _ in 0..<count {
            flakes.append(FoodFlake(
                x: CGFloat.random(in: 0.25...0.75),
                y: CGFloat.random(in: 0.04...0.14),
                drift: CGFloat.random(in: -0.002...0.002),
                size: CGFloat.random(in: 6...11),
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

    private func saveState() {
        if let data = try? JSONEncoder().encode(state) {
            UserDefaults.standard.set(data, forKey: defaultsKey)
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
