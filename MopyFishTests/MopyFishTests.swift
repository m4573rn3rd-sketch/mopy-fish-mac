import AppKit
import Metal
import MetalKit
import SceneKit
import XCTest

final class MopyFishTests: XCTestCase {
    private var datText: String!
    private var manualText: String!

    override func setUpWithError() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let datURL = root.appendingPathComponent("MopyFish/Resources/mopyfish.dat")
        let manualURL = root.appendingPathComponent("MopyFish/Resources/manual_en.txt")
        datText = try String(contentsOf: datURL, encoding: .isoLatin1)
        manualText = try String(contentsOf: manualURL, encoding: .isoLatin1)
    }

    func testParsesAll33RealSyncClipsAndFrames() throws {
        let graph = MopyAnimationGraph.parse(contents: datText)
        XCTAssertEqual(graph.allClips.count, 33)

        let idle = try XCTUnwrap(graph.clipsByID[1])
        XCTAssertEqual(idle.name, "FFRACLP")
        XCTAssertEqual(idle.frames, [1, 2, 3, 4, 5, 6, 7])
        XCTAssertEqual(idle.links.count, 5)

        let feed = try XCTUnwrap(graph.clipsByName["FFEDCLP"])
        XCTAssertEqual(feed.id, 15)
        XCTAssertFalse(feed.frames.isEmpty)

        let maxFrame = graph.allClips.flatMap(\.frames).max() ?? 0
        XCTAssertEqual(maxFrame, 662)
    }

    func testParsesOriginal1997ManualSections() throws {
        let sections = MopyManualParser.parse(manualText)
        XCTAssertEqual(sections.count, 6)
        XCTAssertEqual(sections.first?.id, "OVERVIEW")
        XCTAssertTrue(sections.contains(where: { $0.id == "FEEDING" && $0.body.contains("MOPy") }))
        XCTAssertTrue(sections.contains(where: { $0.id == "ACCESSORIES" && $0.body.contains("800") }))
    }

    @MainActor
    func testBrainFeedingStartleTemperatureAndUnlocks() {
        let graph = MopyAnimationGraph.parse(contents: datText)
        let brain = MopyFishBrain(graphOverride: graph, startTimers: false)

        // Reset to known clean baseline (no store items owned yet)
        brain.state = PersistedMopyState(
            fishName: "Spike",
            points: 0,
            hunger: 0.20,
            energy: 0.85,
            happiness: 0.70,
            health: 1.0,
            temperatureF: 73.0,
            soundEnabled: false,
            unlockAllAccessories: false,
            ownedItems: [],
            equippedItems: [],
            heartFoodCount: 0
        )

        // Hunger below 0.35 -> hungry mood
        XCTAssertEqual(brain.mood, .hungry)

        // Feed -> spawns slowly drifting flakes, chases & eats them, and smoothly routes via bridge frames to FFEDCLP
        brain.feedRegular()
        let initialFlakes = brain.flakes.count
        XCTAssertGreaterThan(initialFlakes, 0)
        XCTAssertGreaterThan(brain.state.hunger, 0.50)

        var reachedFeedClip = false
        for _ in 0..<220 {
            brain.stepAnimation()
            if brain.currentClipName == "FFEDCLP" {
                reachedFeedClip = true
            }
        }
        XCTAssertTrue(reachedFeedClip, "Expected BFS bridge routing to reach FFEDCLP smoothly")
        XCTAssertLessThan(brain.flakes.count, initialFlakes, "Expected fish to actively swim to and eat flakes")

        // Temperature below 67F -> sluggish
        brain.state.temperatureF = 64.0
        XCTAssertEqual(brain.mood, .sluggish)
        brain.adjustTemperature(delta: 9.0)
        XCTAssertEqual(brain.state.temperatureF, 73.0, accuracy: 0.01)

        // Classic accessory point thresholds: 800, 1600, 2400, 3200
        XCTAssertFalse(brain.hasPlant)
        brain.earnMopyPoints(800)
        XCTAssertTrue(brain.hasPlant)
        XCTAssertFalse(brain.hasBubbles)

        brain.earnMopyPoints(800)
        XCTAssertTrue(brain.hasBubbles)
        XCTAssertFalse(brain.hasThermometer)

        brain.earnMopyPoints(800)
        XCTAssertTrue(brain.hasThermometer)
        XCTAssertFalse(brain.hasHeartFood)

        brain.earnMopyPoints(800)
        XCTAssertTrue(brain.hasHeartFood)

        // Click directly on fish center -> startled mood without jarring horizontal mirror flip
        brain.fishOffset = .zero
        brain.handleTankClick(normalizedPoint: CGPoint(x: 0.5, y: 0.5))
        XCTAssertEqual(brain.mood, .startled)
        XCTAssertFalse(brain.isFlippedHorizontally)

        // Deceased & bring back to life
        brain.state.health = 0.0
        XCTAssertEqual(brain.mood, .deceased)
        brain.bringFishToLife()
        XCTAssertEqual(brain.state.health, 1.0, accuracy: 0.001)
        XCTAssertNotEqual(brain.mood, .deceased)
    }

    @MainActor
    func testTamagotchiCareActionsStoreAndPetAdoption() throws {
        let graph = MopyAnimationGraph.parse(contents: datText)
        let brain = MopyFishBrain(graphOverride: graph, startTimers: false)
        brain.state = PersistedMopyState(
            fishName: "Coral",
            personality: .playful,
            points: 2500,
            hunger: 0.80,
            energy: 0.80,
            happiness: 0.60,
            health: 1.0,
            cleanliness: 0.60,
            soundEnabled: false,
            unlockAllAccessories: false,
            ownedItems: [],
            equippedItems: [],
            heartFoodCount: 0,
            medicineCount: 0,
            waterCleanerCount: 0
        )

        // Play Time -> maxes happiness, uses a bit of food & energy, earns +40 pts
        let ptsBeforePlay = brain.state.points
        brain.playWithFish()
        XCTAssertEqual(brain.state.happiness, 1.0, accuracy: 0.001)
        XCTAssertLessThan(brain.state.hunger, 0.80)
        XCTAssertEqual(brain.state.points, ptsBeforePlay + 40)

        // Next Hour -> advances clock and drops vitals by 25%
        brain.advanceOneHour()
        XCTAssertEqual(brain.state.hoursLived, 1)
        XCTAssertLessThan(brain.state.energy, 0.55)

        // Sleep / Nap Time -> moonlit sleep mood, Next Hour finishes nap to 100% Energy
        brain.toggleSleep()
        XCTAssertEqual(brain.mood, .sleeping)
        brain.advanceOneHour()
        XCTAssertFalse(brain.state.isSleeping)
        XCTAssertEqual(brain.state.energy, 1.0, accuracy: 0.001)

        // Aquarium Store -> buy Coral Sea Shell, Sunken Treasure Chest & Water Purifier
        let shellItem = try XCTUnwrap(StoreItem.catalog.first { $0.id == "shell" })
        let chestItem = try XCTUnwrap(StoreItem.catalog.first { $0.id == "chest" })
        let cleanerItem = try XCTUnwrap(StoreItem.catalog.first { $0.id == "cleaner" })

        XCTAssertTrue(brain.buyStoreItem(shellItem))
        XCTAssertTrue(brain.hasShell)
        XCTAssertTrue(brain.buyStoreItem(chestItem))
        XCTAssertTrue(brain.hasChest)

        XCTAssertTrue(brain.buyStoreItem(cleanerItem))
        XCTAssertEqual(brain.state.waterCleanerCount, 2)
        brain.cleanTank()
        XCTAssertEqual(brain.state.cleanliness, 1.0, accuracy: 0.001)
        XCTAssertEqual(brain.state.waterCleanerCount, 1)

        // Adopt new Chill Parrot fish & switch back
        let firstID = brain.state.id
        brain.adoptNewFish(name: "Mochi", personality: .chill)
        XCTAssertEqual(brain.state.fishName, "Mochi")
        XCTAssertEqual(brain.state.personality, .chill)
        XCTAssertEqual(brain.state.energy, 0.20, accuracy: 0.001)

        brain.switchToFish(id: firstID)
        XCTAssertEqual(brain.state.fishName, "Coral")
    }

    @MainActor
    func testStepAnimationAdvancesThroughFramesWithoutCrashing() {
        let graph = MopyAnimationGraph.parse(contents: datText)
        let brain = MopyFishBrain(graphOverride: graph, startTimers: false)
        for _ in 0..<250 {
            brain.stepAnimation()
        }
        XCTAssertTrue((1...662).contains(brain.currentFrameNumber))
    }

    func testMetalDeviceAndShadersCompileCleanly() throws {
        let device = try XCTUnwrap(MTLCreateSystemDefaultDevice(), "Expected Apple Silicon Metal GPU device")
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let shaderURL = root.appendingPathComponent("MopyFish/AquariumShaders.metal")
        let source = try String(contentsOf: shaderURL, encoding: .utf8)

        let pipelines = try MetalPipelines.build(device: device, pixelFormat: .bgra8Unorm, shaderSource: source)
        XCTAssertEqual(pipelines.device.name, device.name)
    }

    @MainActor
    func testUnlockAllAccessoriesAndSpriteMetalTexturesLoad() throws {
        let graph = MopyAnimationGraph.parse(contents: datText)
        let brain = MopyFishBrain(graphOverride: graph, startTimers: false)
        brain.state = PersistedMopyState(
            points: 0,
            soundEnabled: false,
            unlockAllAccessories: false,
            ownedItems: [],
            equippedItems: [],
            heartFoodCount: 0
        )

        XCTAssertFalse(brain.hasPlant)
        XCTAssertFalse(brain.hasBubbles)
        XCTAssertFalse(brain.hasThermometer)
        XCTAssertFalse(brain.hasShell)
        XCTAssertFalse(brain.hasChest)
        XCTAssertFalse(brain.hasHeartFood)

        brain.toggleUnlockAll(true)
        XCTAssertTrue(brain.hasPlant)
        XCTAssertTrue(brain.hasBubbles)
        XCTAssertTrue(brain.hasThermometer)
        XCTAssertTrue(brain.hasShell)
        XCTAssertTrue(brain.hasChest)
        XCTAssertTrue(brain.hasHeartFood)

        brain.toggleUnlockAll(false)
        XCTAssertFalse(brain.hasPlant)
        XCTAssertFalse(brain.hasBubbles)
        XCTAssertFalse(brain.hasThermometer)
        XCTAssertFalse(brain.hasShell)
        XCTAssertFalse(brain.hasChest)
        XCTAssertFalse(brain.hasHeartFood)

        // Verify all accessory sprites (including new Store sprites) and sample fish frame load cleanly into Metal
        let device = try XCTUnwrap(MTLCreateSystemDefaultDevice())
        let loader = MTKTextureLoader(device: device)
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let res = root.appendingPathComponent("MopyFish/Resources")

        for rel in [
            "sprites/PLANT.png",
            "sprites/THERM.png",
            "sprites/BUB1.png",
            "sprites/SHELL.png",
            "sprites/CHEST.png",
            "frames/frame_0001.jpg"
        ] {
            let img = try XCTUnwrap(NSImage(contentsOf: res.appendingPathComponent(rel)), "Missing \(rel)")
            let tex = MetalAquariumRenderer.makeTexture(from: img, using: loader)
            XCTAssertNotNil(tex, "Metal texture upload failed for \(rel)")
            XCTAssertGreaterThan(tex?.width ?? 0, 0)
            XCTAssertGreaterThan(tex?.height ?? 0, 0)
        }
    }

    @MainActor
    func testFishColorsTankmatesAndBlender3DModelLoad() throws {
        let graph = MopyAnimationGraph.parse(contents: datText)
        let brain = MopyFishBrain(graphOverride: graph, startTimers: false)
        brain.state = PersistedMopyState(fishName: "MOPy", soundEnabled: false)

        // Color presets & custom hue
        brain.applyColorPreset(.electricBlue)
        XCTAssertEqual(brain.state.fishHueDegrees, 204.0, accuracy: 0.01)
        brain.setFishColor(hueDegrees: 145.0, saturation: 1.2)
        XCTAssertEqual(brain.state.fishHueDegrees, 145.0, accuracy: 0.01)
        XCTAssertEqual(brain.state.fishSaturation, 1.2, accuracy: 0.01)

        // Render mode toggle (4K Photo <-> 4K 3D Blender)
        XCTAssertEqual(brain.state.renderMode, .classic4KMetal)
        brain.toggleRenderMode()
        XCTAssertEqual(brain.state.renderMode, .blender3D4K)
        brain.toggleRenderMode()
        XCTAssertEqual(brain.state.renderMode, .classic4KMetal)

        // Add & animate companion tankmates
        let buddy1 = try XCTUnwrap(brain.addTankmate(name: "Dory", preset: .electricBlue, scale: 0.72))
        let buddy2 = try XCTUnwrap(brain.addTankmate(name: "Goldie", preset: .goldenSunburst, scale: 0.56))
        XCTAssertEqual(brain.state.tankmates.count, 2)
        for _ in 0..<25 {
            brain.stepAnimation()
        }
        XCTAssertEqual(brain.tankmateSnapshots.count, 2)

        brain.updateTankmateColor(id: buddy1.id, hueDegrees: 280.0, saturation: 1.1)
        XCTAssertEqual(brain.state.tankmates.first(where: { $0.id == buddy1.id })?.hueDegrees ?? 0, 280.0, accuracy: 0.01)
        brain.removeTankmate(id: buddy2.id)
        XCTAssertEqual(brain.state.tankmates.count, 1)

        // Verify Blender 5.3.1 4K 3D Parrot Fish USDZ loads cleanly in SceneKit!
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let usdzURL = root.appendingPathComponent("MopyFish/Resources/models/mopy_parrot_4k.usdz")
        XCTAssertTrue(FileManager.default.fileExists(atPath: usdzURL.path), "Missing Blender USDZ model")
        let scn = try SCNScene(url: usdzURL, options: nil)
        XCTAssertFalse(scn.rootNode.childNodes.isEmpty, "Expected 3D fish geometry nodes in mopy_parrot_4k.usdz")

        // Verify Fish3DOverlayCoordinator.renderer(_:updateAtTime:) is 100% safe on SceneKit's background render thread
        let coordinator = Fish3DOverlayCoordinator(brain: brain)
        let device = try XCTUnwrap(MTLCreateSystemDefaultDevice())
        let offscreenRenderer = SCNRenderer(device: device, options: nil)
        offscreenRenderer.scene = coordinator.scnScene

        let bgDone = expectation(description: "Background SceneKit render tick completes without MainActor crash")
        DispatchQueue.global(qos: .userInteractive).async {
            coordinator.renderer(offscreenRenderer, updateAtTime: 1.0)
            coordinator.renderer(offscreenRenderer, updateAtTime: 1.016)
            bgDone.fulfill()
        }
        wait(for: [bgDone], timeout: 5.0)

        // Render an offscreen 3D snapshot and confirm zero SceneKit magenta shader-error pixels!
        let snapImg = offscreenRenderer.snapshot(atTime: 1.016, with: CGSize(width: 120, height: 120), antialiasingMode: .none)
        let cg = try XCTUnwrap(snapImg.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let rep = NSBitmapImageRep(cgImage: cg)
        var magentaPixels = 0
        for y in stride(from: 0, to: rep.pixelsHigh, by: 3) {
            for x in stride(from: 0, to: rep.pixelsWide, by: 3) {
                if let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB),
                   c.alphaComponent > 0.5,
                   c.redComponent > 0.92, c.greenComponent < 0.08, c.blueComponent > 0.92 {
                    magentaPixels += 1
                }
            }
        }
        XCTAssertEqual(magentaPixels, 0, "Expected zero SceneKit solid-magenta shader error pixels")
    }
}
