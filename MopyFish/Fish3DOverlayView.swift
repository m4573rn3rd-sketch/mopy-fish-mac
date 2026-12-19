import AppKit
import Combine
import CoreImage
import SceneKit
import SwiftUI

/// Transparent Metal-backed SCNView that lets all mouse clicks pass straight through to the Metal aquarium below.
final class PassthroughAquariumSCNView: SCNView {
    override var isOpaque: Bool { false }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }
}

/// Thread-safe snapshot copied on `@MainActor` and read lock-safely on SceneKit's background render thread.
struct Fish3DRenderSnapshot: Sendable {
    struct MateSnapshot: Sendable {
        let id: UUID
        let hueDegrees: Float
        let saturationScale: Float
        let scale: Float
        let depthLayer: Float
        let offsetX: Float
        let offsetY: Float
    }

    var offsetX: Float = 0
    var offsetY: Float = 0
    var hueDegrees: Float = 0
    var saturationScale: Float = 1
    var isSleeping: Bool = false
    var isDead: Bool = false
    var hasFlakes: Bool = false
    var tankmates: [MateSnapshot] = []
}

/// Live native 4K+ Metal-backed 3D renderer for the Blender-sculpted Parrot Fish & tankmates.
final class Fish3DOverlayCoordinator: NSObject, SCNSceneRendererDelegate {
    private let scene = SCNScene()
    private let prototypeNode: SCNNode?
    private let baseBodyCIImage: CIImage?
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])
    private let shiftedTextureCache = NSCache<NSString, CGImage>()
    private let keyLightNode = SCNNode()
    private let rimLightNode = SCNNode()

    private let snapshotLock = NSLock()
    private var latestSnapshot = Fish3DRenderSnapshot()
    private var cancellables = Set<AnyCancellable>()
    private var syncTimer: Timer?
    private weak var observedBrain: MopyFishBrain?

    private final class Fish3DInstance {
        let rootNode: SCNNode
        let bodySpinNode: SCNNode
        let tailNode: SCNNode?
        let pecLNode: SCNNode?
        let pecRNode: SCNNode?
        let bodyMaterials: [SCNMaterial]
        let finMaterials: [SCNMaterial]
        var smoothPos = SIMD3<Float>(0, 0, 0)
        var smoothYaw: Float = -0.22
        var smoothPitch: Float = 0.0
        var lastHue: Float = -999
        var lastSat: Float = -999
        let phase: Double

        init(
            root: SCNNode,
            bodySpin: SCNNode,
            bodyMaterials: [SCNMaterial],
            finMaterials: [SCNMaterial],
            phase: Double
        ) {
            self.rootNode = root
            self.bodySpinNode = bodySpin
            self.tailNode = bodySpin.childNode(withName: "TailFin", recursively: true)
            self.pecLNode = bodySpin.childNode(withName: "PectoralFinL", recursively: true)
            self.pecRNode = bodySpin.childNode(withName: "PectoralFinR", recursively: true)
            self.bodyMaterials = bodyMaterials
            self.finMaterials = finMaterials
            self.phase = phase
        }
    }

    private var heroFish: Fish3DInstance?
    private var tankmateNodes: [UUID: Fish3DInstance] = [:]

    @MainActor
    init(brain: MopyFishBrain, bundle: Bundle = .main) {
        self.observedBrain = brain
        self.shiftedTextureCache.countLimit = 24
        let loaded = Self.loadBlenderFishPrototype(in: bundle)
        self.prototypeNode = loaded.node
        self.baseBodyCIImage = loaded.bodyCIImage
        super.init()
        setupScene()
        captureSnapshotFromMainActor(brain: brain)

        // Keep the thread-safe snapshot fresh from @MainActor whenever brain publishes or on a light 30 Hz sync
        brain.objectWillChange
            .sink { [weak self, weak brain] _ in
                guard let self, let brain else { return }
                DispatchQueue.main.async {
                    self.captureSnapshotFromMainActor(brain: brain)
                }
            }
            .store(in: &cancellables)

        syncTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self, weak brain] _ in
            guard let self, let brain else { return }
            Task { @MainActor in
                self.captureSnapshotFromMainActor(brain: brain)
            }
        }
    }

    deinit {
        syncTimer?.invalidate()
    }

    @MainActor
    func captureSnapshotFromMainActor(brain: MopyFishBrain) {
        let mates = brain.tankmateSnapshots.map {
            Fish3DRenderSnapshot.MateSnapshot(
                id: $0.id,
                hueDegrees: $0.hueDegrees,
                saturationScale: $0.saturationScale,
                scale: $0.scale,
                depthLayer: $0.depthLayer,
                offsetX: Float($0.offset.width),
                offsetY: Float($0.offset.height)
            )
        }
        let next = Fish3DRenderSnapshot(
            offsetX: Float(brain.fishOffset.width),
            offsetY: Float(brain.fishOffset.height),
            hueDegrees: Float(brain.state.fishHueDegrees),
            saturationScale: Float(brain.state.fishSaturation),
            isSleeping: brain.state.isSleeping,
            isDead: brain.state.health <= 0.01,
            hasFlakes: !brain.flakes.isEmpty,
            tankmates: mates
        )
        snapshotLock.lock()
        latestSnapshot = next
        snapshotLock.unlock()
    }

    private func readSnapshot() -> Fish3DRenderSnapshot {
        snapshotLock.lock()
        let copy = latestSnapshot
        snapshotLock.unlock()
        return copy
    }

    var scnScene: SCNScene { scene }

    @MainActor
    func attach(to view: SCNView) {
        view.wantsLayer = true
        view.layer?.isOpaque = false
        view.layer?.backgroundColor = NSColor.clear.cgColor
        view.scene = scene
        view.backgroundColor = .clear
        view.allowsCameraControl = false
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 60
        view.isPlaying = true
        view.loops = true
        view.delegate = self
    }

    static func loadBlenderFishPrototype(in bundle: Bundle = .main) -> (node: SCNNode?, bodyCIImage: CIImage?) {
        let url: URL? =
            bundle.url(forResource: "mopy_parrot_4k", withExtension: "usdz", subdirectory: "models")
            ?? bundle.url(forResource: "mopy_parrot_4k", withExtension: "usdz")
            ?? bundle.resourceURL?
                .appendingPathComponent("models")
                .appendingPathComponent("mopy_parrot_4k.usdz")

        guard let modelURL = url,
              FileManager.default.fileExists(atPath: modelURL.path),
              let loaded = try? SCNScene(url: modelURL, options: nil) else {
            return (nil, nil)
        }

        // Extract base scale texture from the USDZ archive so CoreImage can hue-morph it cleanly at 0 shader-error risk
        var bodyCI: CIImage? = nil
        loaded.rootNode.enumerateHierarchy { node, _ in
            guard bodyCI == nil, let mats = node.geometry?.materials else { return }
            for mat in mats where (mat.name ?? "").lowercased().contains("body") {
                if let img = mat.diffuse.contents as? NSImage,
                   let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                    bodyCI = CIImage(cgImage: cg)
                } else if let texURL = mat.diffuse.contents as? URL {
                    // Handle USDZ sub-file query (?offset=...&size=...) by reading slice directly!
                    if let comps = URLComponents(url: texURL, resolvingAgainstBaseURL: false),
                       let offStr = comps.queryItems?.first(where: { $0.name == "offset" })?.value,
                       let szStr = comps.queryItems?.first(where: { $0.name == "size" })?.value,
                       let offset = Int(offStr), let size = Int(szStr),
                       let fh = try? FileHandle(forReadingFrom: modelURL) {
                        try? fh.seek(toOffset: UInt64(offset))
                        if let slice = try? fh.read(upToCount: size),
                           let ci = CIImage(data: slice) {
                            bodyCI = ci
                        }
                        try? fh.close()
                    } else if let ci = CIImage(contentsOf: texURL) {
                        bodyCI = ci
                    }
                }
            }
        }

        let container = SCNNode()
        for child in loaded.rootNode.childNodes {
            container.addChildNode(child.clone())
        }
        return (container, bodyCI)
    }

    private func setupScene() {
        scene.background.contents = NSColor.clear

        // Camera framing the aquarium cleanly at native 4K+ resolution
        let cam = SCNCamera()
        cam.fieldOfView = 36
        cam.zNear = 0.1
        cam.zFar = 50.0
        let camNode = SCNNode()
        camNode.camera = cam
        camNode.position = SCNVector3(0, 0.05, 5.8)
        scene.rootNode.addChildNode(camNode)

        // Warm sunlit overhead underwater key light
        let keyLight = SCNLight()
        keyLight.type = .directional
        keyLight.intensity = 1350
        keyLight.color = NSColor(calibratedRed: 0.96, green: 0.98, blue: 1.0, alpha: 1.0)
        keyLightNode.light = keyLight
        keyLightNode.eulerAngles = SCNVector3(-0.55, 0.40, 0)
        scene.rootNode.addChildNode(keyLightNode)

        // Cool cyan underwater caustic rim light
        let rimLight = SCNLight()
        rimLight.type = .directional
        rimLight.intensity = 750
        rimLight.color = NSColor(calibratedRed: 0.35, green: 0.85, blue: 1.0, alpha: 1.0)
        rimLightNode.light = rimLight
        rimLightNode.eulerAngles = SCNVector3(0.45, -2.55, 0)
        scene.rootNode.addChildNode(rimLightNode)

        // Soft underwater ambient bounce
        let amb = SCNLight()
        amb.type = .ambient
        amb.intensity = 500
        amb.color = NSColor(calibratedRed: 0.45, green: 0.65, blue: 0.78, alpha: 1.0)
        let ambNode = SCNNode()
        ambNode.light = amb
        scene.rootNode.addChildNode(ambNode)

        // Spawn hero MOPy 3D fish
        if let hero = makeFishInstance(scale: 0.88, phase: 0.0) {
            scene.rootNode.addChildNode(hero.rootNode)
            heroFish = hero
        }
    }

    private func makeFishInstance(scale: Float, phase: Double) -> Fish3DInstance? {
        guard let proto = prototypeNode else { return nil }
        let root = SCNNode()
        let spin = SCNNode()
        let modelCopy = proto.clone()

        // Blender exported Z-up, +X forward -> rotate -90° around X so fish stands upright side-on (+Y up, +X right)
        modelCopy.eulerAngles = SCNVector3(-CGFloat.pi / 2.0, 0, 0)

        var bodyMats: [SCNMaterial] = []
        var finMats: [SCNMaterial] = []

        // Deep-copy geometries & materials so each fish in the school has independent live PBR colors!
        modelCopy.enumerateHierarchy { node, _ in
            guard let geom = node.geometry else { return }
            let clonedGeom = geom.copy() as! SCNGeometry
            clonedGeom.materials = geom.materials.map { orig in
                let m = orig.copy() as! SCNMaterial
                let mName = (m.name ?? "").lowercased()
                if mName.contains("body") {
                    bodyMats.append(m)
                } else if mName.contains("fin") {
                    finMats.append(m)
                }
                // Eyes (ParrotIrisMat / ParrotPupilMat) stay untouched!
                return m
            }
            node.geometry = clonedGeom
        }

        spin.addChildNode(modelCopy)
        spin.scale = SCNVector3(CGFloat(scale), CGFloat(scale), CGFloat(scale))
        root.addChildNode(spin)

        return Fish3DInstance(
            root: root,
            bodySpin: spin,
            bodyMaterials: bodyMats,
            finMaterials: finMats,
            phase: phase
        )
    }

    private func applyColor(to fish: Fish3DInstance, hueDegrees: Float, saturation: Float) {
        let qHue = round(hueDegrees / 4.0) * 4.0
        let qSat = round(max(0.05, min(1.5, saturation)) * 20.0) / 20.0
        guard abs(qHue - fish.lastHue) > 0.5 || abs(qSat - fish.lastSat) > 0.01 else { return }
        fish.lastHue = qHue
        fish.lastSat = qSat

        // 1. Shift PBR fin color smoothly around the HSB wheel from base coral-orange (hue ~ 0.042)
        var targetHue = (0.042 + Double(qHue) / 360.0).truncatingRemainder(dividingBy: 1.0)
        if targetHue < 0 { targetHue += 1.0 }
        let finSat = min(1.0, max(0.05, 0.90 * Double(qSat)))
        let finColor = NSColor(calibratedHue: targetHue, saturation: finSat, brightness: 0.95, alpha: 0.90)
        for mat in fish.finMaterials {
            mat.diffuse.contents = finColor
        }

        // 2. Shift iridescent diamond-scale body texture using GPU CoreImage (cached per quantized color)
        if let baseCI = baseBodyCIImage {
            let key = "\(Int(qHue))_\(Int(qSat * 100))" as NSString
            let shiftedCG: CGImage?
            if let cached = shiftedTextureCache.object(forKey: key) {
                shiftedCG = cached
            } else {
                var img = baseCI
                if abs(qHue) > 0.5, let hueFilter = CIFilter(name: "CIHueAdjust") {
                    hueFilter.setValue(img, forKey: kCIInputImageKey)
                    hueFilter.setValue(NSNumber(value: -qHue * .pi / 180.0), forKey: kCIInputAngleKey)
                    if let out = hueFilter.outputImage { img = out }
                }
                if abs(qSat - 1.0) > 0.02, let satFilter = CIFilter(name: "CIColorControls") {
                    satFilter.setValue(img, forKey: kCIInputImageKey)
                    satFilter.setValue(NSNumber(value: qSat), forKey: kCIInputSaturationKey)
                    if let out = satFilter.outputImage { img = out }
                }
                if let rendered = ciContext.createCGImage(img, from: baseCI.extent) {
                    shiftedTextureCache.setObject(rendered, forKey: key)
                    shiftedCG = rendered
                } else {
                    shiftedCG = nil
                }
            }
            if let cg = shiftedCG {
                for mat in fish.bodyMaterials {
                    mat.diffuse.contents = cg
                }
            }
        } else {
            let bodyColor = NSColor(calibratedHue: targetHue, saturation: finSat, brightness: 0.95, alpha: 1.0)
            for mat in fish.bodyMaterials {
                mat.diffuse.contents = bodyColor
            }
        }
    }

    // Runs on SceneKit's background render thread — strictly lock-safe, zero MainActor calls!
    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        let snap = readSnapshot()

        // Smooth moonlit lighting during sleep
        let targetKeyIntensity: CGFloat = snap.isSleeping ? 420 : 1350
        if let light = keyLightNode.light {
            light.intensity += (targetKeyIntensity - light.intensity) * 0.06
        }
        let targetRimIntensity: CGFloat = snap.isSleeping ? 950 : 750
        if let light = rimLightNode.light {
            light.intensity += (targetRimIntensity - light.intensity) * 0.06
        }

        // Update hero MOPy
        if let hero = heroFish {
            applyColor(to: hero, hueDegrees: snap.hueDegrees, saturation: snap.saturationScale)
            animateFish(
                hero,
                targetX: snap.offsetX / 92.0,
                targetY: -snap.offsetY / 92.0,
                targetZ: 0.0,
                time: time,
                isSleeping: snap.isSleeping,
                isDead: snap.isDead,
                excited: snap.hasFlakes
            )
        }

        // Sync & animate all companion tankmates in 3D!
        let activeIDs = Set(snap.tankmates.map(\.id))
        for (id, inst) in tankmateNodes where !activeIDs.contains(id) {
            inst.rootNode.removeFromParentNode()
            tankmateNodes.removeValue(forKey: id)
        }

        for (idx, mate) in snap.tankmates.enumerated() {
            let inst: Fish3DInstance
            if let existing = tankmateNodes[mate.id] {
                inst = existing
            } else if let created = makeFishInstance(scale: 0.80 * mate.scale, phase: Double(idx + 1) * 1.7) {
                scene.rootNode.addChildNode(created.rootNode)
                tankmateNodes[mate.id] = created
                inst = created
            } else {
                continue
            }

            applyColor(to: inst, hueDegrees: mate.hueDegrees, saturation: mate.saturationScale)
            animateFish(
                inst,
                targetX: mate.offsetX / 92.0,
                targetY: -mate.offsetY / 92.0,
                targetZ: mate.depthLayer * 1.25,
                time: time,
                isSleeping: snap.isSleeping,
                isDead: false,
                excited: snap.hasFlakes
            )
        }
    }

    private func animateFish(
        _ fish: Fish3DInstance,
        targetX: Float,
        targetY: Float,
        targetZ: Float,
        time: TimeInterval,
        isSleeping: Bool,
        isDead: Bool,
        excited: Bool
    ) {
        let prevPos = fish.smoothPos
        let desired = SIMD3<Float>(targetX, targetY, targetZ)
        let alpha: Float = excited ? 0.08 : 0.045
        fish.smoothPos += (desired - fish.smoothPos) * alpha

        let dx = fish.smoothPos.x - prevPos.x
        let dy = fish.smoothPos.y - prevPos.y
        let speed = hypot(dx, dy)

        // Smooth 3D heading turn toward swimming direction (never snaps!)
        if abs(dx) > 0.0008 {
            let targetYaw: Float = dx >= 0 ? -0.22 : (Float.pi + 0.22)
            var diff = targetYaw - fish.smoothYaw
            while diff > Float.pi { diff -= 2 * Float.pi }
            while diff < -Float.pi { diff += 2 * Float.pi }
            fish.smoothYaw += diff * 0.075
        }

        let targetPitch = max(-0.42, min(0.42, dy * 18.0))
        fish.smoothPitch += (targetPitch - fish.smoothPitch) * 0.08

        let t = Float(time + fish.phase)
        let swimFreq: Float = isSleeping ? 2.2 : (excited ? 7.8 : 4.4)
        let swimAmp: Float = isDead ? 0.0 : (isSleeping ? 0.04 : (0.09 + min(0.12, speed * 5.0)))

        let bobY = isDead ? 0.0 : sin(t * 1.6) * 0.045
        fish.rootNode.position = SCNVector3(
            CGFloat(fish.smoothPos.x),
            CGFloat(fish.smoothPos.y + bobY),
            CGFloat(fish.smoothPos.z)
        )

        let bodySwayYaw = sin(t * swimFreq) * swimAmp
        let rollZ: Float = isDead ? Float.pi : (sin(t * 1.4) * 0.045 + fish.smoothPitch * (cos(fish.smoothYaw) >= 0 ? 1.0 : -1.0))
        fish.bodySpinNode.eulerAngles = SCNVector3(
            CGFloat(sin(t * 1.9) * 0.03),
            CGFloat(fish.smoothYaw + bodySwayYaw),
            CGFloat(rollZ)
        )

        let tailYaw = CGFloat(-sin(t * swimFreq - 0.8) * (swimAmp * 2.4))
        fish.tailNode?.eulerAngles.y = tailYaw
        let pecFlutter = CGFloat(isDead ? 0.0 : sin(t * (swimFreq * 1.25)) * (isSleeping ? 0.10 : 0.28))
        fish.pecLNode?.eulerAngles.y = pecFlutter
        fish.pecRNode?.eulerAngles.y = -pecFlutter
    }
}

struct Fish3DOverlayView: NSViewRepresentable {
    @ObservedObject var brain: MopyFishBrain

    func makeCoordinator() -> Fish3DOverlayCoordinator {
        Fish3DOverlayCoordinator(brain: brain)
    }

    func makeNSView(context: Context) -> PassthroughAquariumSCNView {
        let view = PassthroughAquariumSCNView(
            frame: .zero,
            options: [SCNView.Option.preferredRenderingAPI.rawValue: SCNRenderingAPI.metal.rawValue]
        )
        context.coordinator.attach(to: view)
        return view
    }

    func updateNSView(_ nsView: PassthroughAquariumSCNView, context: Context) {
        context.coordinator.captureSnapshotFromMainActor(brain: brain)
    }
}
