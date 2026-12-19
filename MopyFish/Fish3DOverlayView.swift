import AppKit
import Combine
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
        let colorableMaterials: [SCNMaterial]
        var smoothPos = SIMD3<Float>(0, 0, 0)
        var smoothYaw: Float = -0.22
        var smoothPitch: Float = 0.0
        var lastHue: Float = -999
        var lastSat: Float = -999
        let phase: Double

        init(root: SCNNode, bodySpin: SCNNode, colorableMaterials: [SCNMaterial], phase: Double) {
            self.rootNode = root
            self.bodySpinNode = bodySpin
            self.tailNode = bodySpin.childNode(withName: "TailFin", recursively: true)
            self.pecLNode = bodySpin.childNode(withName: "PectoralFinL", recursively: true)
            self.pecRNode = bodySpin.childNode(withName: "PectoralFinR", recursively: true)
            self.colorableMaterials = colorableMaterials
            self.phase = phase
        }

        func applyColor(hueDegrees: Float, saturation: Float) {
            guard abs(hueDegrees - lastHue) > 0.25 || abs(saturation - lastSat) > 0.01 else { return }
            lastHue = hueDegrees
            lastSat = saturation
            let hueRad = hueDegrees * .pi / 180.0
            for mat in colorableMaterials {
                mat.setValue(NSNumber(value: hueRad), forKey: "mopyHueRad")
                mat.setValue(NSNumber(value: max(0.05, saturation)), forKey: "mopySatScale")
            }
        }
    }

    private var heroFish: Fish3DInstance?
    private var tankmateNodes: [UUID: Fish3DInstance] = [:]

    /// SceneKit fragment shader modifier (standard SceneKit GLSL/Metal syntax) for live HSV hue & saturation morphing.
    private static let hsvShaderModifier = """
    #pragma arguments
    float mopyHueRad;
    float mopySatScale;
    #pragma body
    vec3 _c = _output.color.rgb;
    float _luma = dot(_c, vec3(0.299, 0.587, 0.114));
    _c = mix(vec3(_luma), _c, mopySatScale);
    if (abs(mopyHueRad) > 0.001) {
        vec3 _k = vec3(0.57735027, 0.57735027, 0.57735027);
        float _ca = cos(mopyHueRad);
        float _sa = sin(mopyHueRad);
        _c = _c * _ca + cross(_k, _c) * _sa + _k * dot(_k, _c) * (1.0 - _ca);
    }
    _output.color.rgb = clamp(_c, 0.0, 1.0);
    """

    @MainActor
    init(brain: MopyFishBrain, bundle: Bundle = .main) {
        self.observedBrain = brain
        self.prototypeNode = Self.loadBlenderFishPrototype(in: bundle)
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

    static func loadBlenderFishPrototype(in bundle: Bundle = .main) -> SCNNode? {
        let url: URL? =
            bundle.url(forResource: "mopy_parrot_4k", withExtension: "usdz", subdirectory: "models")
            ?? bundle.url(forResource: "mopy_parrot_4k", withExtension: "usdz")
            ?? bundle.resourceURL?
                .appendingPathComponent("models")
                .appendingPathComponent("mopy_parrot_4k.usdz")

        guard let modelURL = url,
              FileManager.default.fileExists(atPath: modelURL.path),
              let loaded = try? SCNScene(url: modelURL, options: nil) else {
            return nil
        }

        let container = SCNNode()
        for child in loaded.rootNode.childNodes {
            container.addChildNode(child.clone())
        }
        return container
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
        camNode.position = SCNVector3(0, 0.05, 6.2)
        scene.rootNode.addChildNode(camNode)

        // Warm sunlit overhead underwater key light
        let keyLight = SCNLight()
        keyLight.type = .directional
        keyLight.intensity = 1250
        keyLight.color = NSColor(calibratedRed: 0.96, green: 0.98, blue: 1.0, alpha: 1.0)
        keyLightNode.light = keyLight
        keyLightNode.eulerAngles = SCNVector3(-0.65, 0.35, 0)
        scene.rootNode.addChildNode(keyLightNode)

        // Cool cyan underwater caustic rim light
        let rimLight = SCNLight()
        rimLight.type = .directional
        rimLight.intensity = 780
        rimLight.color = NSColor(calibratedRed: 0.35, green: 0.85, blue: 1.0, alpha: 1.0)
        rimLightNode.light = rimLight
        rimLightNode.eulerAngles = SCNVector3(0.45, -2.55, 0)
        scene.rootNode.addChildNode(rimLightNode)

        // Soft underwater ambient bounce
        let amb = SCNLight()
        amb.type = .ambient
        amb.intensity = 420
        amb.color = NSColor(calibratedRed: 0.35, green: 0.58, blue: 0.72, alpha: 1.0)
        let ambNode = SCNNode()
        ambNode.light = amb
        scene.rootNode.addChildNode(ambNode)

        // Spawn hero MOPy 3D fish
        if let hero = makeFishInstance(scale: 0.86, phase: 0.0) {
            scene.rootNode.addChildNode(hero.rootNode)
            heroFish = hero
        }
    }

    private func makeFishInstance(scale: Float, phase: Double) -> Fish3DInstance? {
        guard let proto = prototypeNode else { return nil }
        let root = SCNNode()
        let spin = SCNNode()
        let modelCopy = proto.clone()

        // Normalize orientation so fish stands upright (+Y up, +X forward) regardless of USDZ axis conversion
        let (bmin, bmax) = modelCopy.boundingBox
        let dx = bmax.x - bmin.x
        let dy = bmax.y - bmin.y
        let dz = bmax.z - bmin.z
        if dz > dy * 1.15 && dx >= dy {
            modelCopy.eulerAngles = SCNVector3(-CGFloat.pi / 2.0, 0, 0)
        }

        // Deep-copy geometries & materials so each fish in the school has its own live color morph!
        var colorable: [SCNMaterial] = []
        modelCopy.enumerateHierarchy { node, _ in
            guard let geom = node.geometry else { return }
            let clonedGeom = geom.copy() as! SCNGeometry
            let nodeName = (node.name ?? "").lowercased()
            let isEye = nodeName.contains("eye") || nodeName.contains("iris") || nodeName.contains("pupil")
            clonedGeom.materials = geom.materials.map { orig in
                let m = orig.copy() as! SCNMaterial
                if !isEye {
                    m.shaderModifiers = [.fragment: Self.hsvShaderModifier]
                    m.setValue(NSNumber(value: Float(0.0)), forKey: "mopyHueRad")
                    m.setValue(NSNumber(value: Float(1.0)), forKey: "mopySatScale")
                    colorable.append(m)
                }
                return m
            }
            node.geometry = clonedGeom
        }

        spin.addChildNode(modelCopy)
        spin.scale = SCNVector3(CGFloat(scale), CGFloat(scale), CGFloat(scale))
        root.addChildNode(spin)

        return Fish3DInstance(root: root, bodySpin: spin, colorableMaterials: colorable, phase: phase)
    }

    // Runs on SceneKit's background render thread — strictly lock-safe, zero MainActor calls!
    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        let snap = readSnapshot()

        // Smooth moonlit lighting during sleep
        let targetKeyIntensity: CGFloat = snap.isSleeping ? 420 : 1250
        if let light = keyLightNode.light {
            light.intensity += (targetKeyIntensity - light.intensity) * 0.06
        }
        let targetRimIntensity: CGFloat = snap.isSleeping ? 950 : 780
        if let light = rimLightNode.light {
            light.intensity += (targetRimIntensity - light.intensity) * 0.06
        }

        // Update hero MOPy
        if let hero = heroFish {
            hero.applyColor(hueDegrees: snap.hueDegrees, saturation: snap.saturationScale)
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

            inst.applyColor(hueDegrees: mate.hueDegrees, saturation: mate.saturationScale)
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
