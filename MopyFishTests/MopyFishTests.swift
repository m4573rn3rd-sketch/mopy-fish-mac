import AppKit
import Metal
import MetalKit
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

        let feed = try XCTUnwrap(graph.clipsByID[15])
        XCTAssertEqual(feed.name, "FFEDCLP")
        XCTAssertEqual(feed.frames.count, 30)

        let startle = try XCTUnwrap(graph.clipsByID[31])
        XCTAssertEqual(startle.name, "FRALEFTCLICK1")

        // Verify all referenced frames lie within extracted 1..662 range
        for clip in graph.allClips {
            XCTAssertFalse(clip.frames.isEmpty, "Clip \(clip.name) has no frames")
            for f in clip.frames {
                XCTAssertTrue((1...662).contains(f), "Out-of-range frame \(f) in clip \(clip.name)")
            }
            for link in clip.links {
                XCTAssertNotNil(graph.clipsByID[link.targetClipID], "Missing target clip \(link.targetClipID)")
            }
        }
    }

    func testParsesOriginal1997ManualSections() {
        let sections = MopyManualParser.parse(manualText)
        XCTAssertEqual(sections.count, 6)
        XCTAssertEqual(sections.first?.id, "OVERVIEW")
        XCTAssertTrue(sections.first?.body.contains("Parrot Fish") == true)
    }

    @MainActor
    func testBrainFeedingStartleTemperatureAndUnlocks() {
        let graph = MopyAnimationGraph.parse(contents: datText)
        let brain = MopyFishBrain(graphOverride: graph, startTimers: false)

        // Reset to known clean baseline
        brain.state = PersistedMopyState(
            fishName: "Spike",
            points: 0,
            hunger: 0.20,
            happiness: 0.70,
            health: 1.0,
            temperatureF: 73.0,
            soundEnabled: false,
            unlockAllAccessories: false
        )

        // Hunger below 0.30 -> hungry mood
        XCTAssertEqual(brain.mood, .hungry)

        // Feed -> spawns flakes, restores hunger, and smoothly routes via bridge frames to FFEDCLP
        brain.feedRegular()
        XCTAssertFalse(brain.flakes.isEmpty)
        XCTAssertGreaterThan(brain.state.hunger, 0.50)

        var reachedFeedClip = false
        for _ in 0..<220 {
            brain.stepAnimation()
            if brain.currentClipName == "FFEDCLP" {
                reachedFeedClip = true
                break
            }
        }
        XCTAssertTrue(reachedFeedClip, "Expected BFS bridge routing to reach FFEDCLP smoothly")

        // Temperature below 67F -> sluggish
        brain.state.temperatureF = 64.0
        XCTAssertEqual(brain.mood, .sluggish)
        brain.adjustTemperature(delta: 9.0)
        XCTAssertEqual(brain.state.temperatureF, 73.0, accuracy: 0.01)

        // Accessory thresholds: 800, 1600, 2400, 3200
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
        brain.state = PersistedMopyState(points: 0, soundEnabled: false, unlockAllAccessories: false)

        XCTAssertFalse(brain.hasPlant)
        XCTAssertFalse(brain.hasBubbles)
        XCTAssertFalse(brain.hasThermometer)
        XCTAssertFalse(brain.hasHeartFood)

        brain.toggleUnlockAll(true)
        XCTAssertTrue(brain.hasPlant)
        XCTAssertTrue(brain.hasBubbles)
        XCTAssertTrue(brain.hasThermometer)
        XCTAssertTrue(brain.hasHeartFood)

        brain.toggleUnlockAll(false)
        XCTAssertFalse(brain.hasPlant)
        XCTAssertFalse(brain.hasBubbles)
        XCTAssertFalse(brain.hasThermometer)
        XCTAssertFalse(brain.hasHeartFood)

        // Verify all accessory sprites and sample fish frame load cleanly into Metal textures
        let device = try XCTUnwrap(MTLCreateSystemDefaultDevice())
        let loader = MTKTextureLoader(device: device)
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let res = root.appendingPathComponent("MopyFish/Resources")

        for rel in ["sprites/PLANT.png", "sprites/THERM.png", "sprites/BUB1.png", "frames/frame_0001.jpg"] {
            let img = try XCTUnwrap(NSImage(contentsOf: res.appendingPathComponent(rel)), "Missing \(rel)")
            let tex = MetalAquariumRenderer.makeTexture(from: img, using: loader)
            XCTAssertNotNil(tex, "Metal texture upload failed for \(rel)")
            XCTAssertGreaterThan(tex?.width ?? 0, 0)
            XCTAssertGreaterThan(tex?.height ?? 0, 0)
        }
    }
}
