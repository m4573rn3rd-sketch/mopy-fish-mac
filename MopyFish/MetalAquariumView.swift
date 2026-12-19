import AppKit
import Metal
import MetalKit
import simd
import SwiftUI

// Must match AquariumShaders.metal struct layouts exactly
struct WaterUniformsGPU {
    var resolution: SIMD2<Float>
    var time: Float
    var causticsEnabled: Float
    var rippleCenter: SIMD2<Float>
    var rippleAge: Float
    var temperatureNorm: Float
    var nightAmount: Float
    var cleanliness: Float
    var _pad: SIMD2<Float> = .zero
}

struct SpriteUniformsGPU {
    var center: SIMD2<Float>
    var size: SIMD2<Float>
    var flipX: Float
    var flipY: Float
    var keyLow: Float
    var keyHigh: Float
    var opacity: Float
    var causticsAmount: Float
    var time: Float
    var rippleAge: Float
    var rippleCenter: SIMD2<Float>
    var frameBlend: Float
    var waveAmount: Float
    var tintColor: SIMD4<Float>
    var colorParams: SIMD4<Float>
}

struct ParticleInstanceGPU {
    var center: SIMD2<Float>
    var size: SIMD2<Float>
    var color: SIMD4<Float>
    var kind: Float
    var phase: Float
    var _pad: SIMD2<Float> = .zero
}

struct MetalPipelines {
    let device: MTLDevice
    let commandQueue: MTLCommandQueue
    let backdropPipeline: MTLRenderPipelineState
    let spritePipeline: MTLRenderPipelineState
    let fishBlendPipeline: MTLRenderPipelineState
    let particlePipeline: MTLRenderPipelineState
    let linearSampler: MTLSamplerState

    static func build(
        device: MTLDevice,
        pixelFormat: MTLPixelFormat = .bgra8Unorm,
        shaderSource: String
    ) throws -> MetalPipelines {
        guard let queue = device.makeCommandQueue() else {
            throw NSError(domain: "MetalAquarium", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to create MTLCommandQueue"])
        }

        let library = try device.makeLibrary(source: shaderSource, options: nil)
        guard let bgVert = library.makeFunction(name: "backdropVertex"),
              let bgFrag = library.makeFunction(name: "waterBackdropFragment"),
              let spVert = library.makeFunction(name: "spriteVertex"),
              let spFrag = library.makeFunction(name: "aquariumSpriteFragment"),
              let fishFrag = library.makeFunction(name: "fishBlendFragment"),
              let ptVert = library.makeFunction(name: "particleVertex"),
              let ptFrag = library.makeFunction(name: "particleFragment") else {
            throw NSError(domain: "MetalAquarium", code: 2, userInfo: [NSLocalizedDescriptionKey: "Missing shader functions in AquariumShaders.metal"])
        }

        let bgDesc = MTLRenderPipelineDescriptor()
        bgDesc.vertexFunction = bgVert
        bgDesc.fragmentFunction = bgFrag
        bgDesc.colorAttachments[0].pixelFormat = pixelFormat
        let bgPipe = try device.makeRenderPipelineState(descriptor: bgDesc)

        let spDesc = MTLRenderPipelineDescriptor()
        spDesc.vertexFunction = spVert
        spDesc.fragmentFunction = spFrag
        configureAlphaBlending(spDesc.colorAttachments[0], pixelFormat: pixelFormat)
        let spPipe = try device.makeRenderPipelineState(descriptor: spDesc)

        let fishDesc = MTLRenderPipelineDescriptor()
        fishDesc.vertexFunction = spVert
        fishDesc.fragmentFunction = fishFrag
        configureAlphaBlending(fishDesc.colorAttachments[0], pixelFormat: pixelFormat)
        let fishPipe = try device.makeRenderPipelineState(descriptor: fishDesc)

        let ptDesc = MTLRenderPipelineDescriptor()
        ptDesc.vertexFunction = ptVert
        ptDesc.fragmentFunction = ptFrag
        configureAlphaBlending(ptDesc.colorAttachments[0], pixelFormat: pixelFormat)
        let ptPipe = try device.makeRenderPipelineState(descriptor: ptDesc)

        let sampDesc = MTLSamplerDescriptor()
        sampDesc.minFilter = .linear
        sampDesc.magFilter = .linear
        sampDesc.sAddressMode = .clampToEdge
        sampDesc.tAddressMode = .clampToEdge
        guard let sampler = device.makeSamplerState(descriptor: sampDesc) else {
            throw NSError(domain: "MetalAquarium", code: 3, userInfo: [NSLocalizedDescriptionKey: "Failed to create MTLSamplerState"])
        }

        return MetalPipelines(
            device: device,
            commandQueue: queue,
            backdropPipeline: bgPipe,
            spritePipeline: spPipe,
            fishBlendPipeline: fishPipe,
            particlePipeline: ptPipe,
            linearSampler: sampler
        )
    }

    private static func configureAlphaBlending(
        _ att: MTLRenderPipelineColorAttachmentDescriptor?,
        pixelFormat: MTLPixelFormat
    ) {
        att?.pixelFormat = pixelFormat
        att?.isBlendingEnabled = true
        att?.rgbBlendOperation = .add
        att?.alphaBlendOperation = .add
        att?.sourceRGBBlendFactor = .sourceAlpha
        att?.destinationRGBBlendFactor = .oneMinusSourceAlpha
        att?.sourceAlphaBlendFactor = .one
        att?.destinationAlphaBlendFactor = .oneMinusSourceAlpha
    }

    static func loadShaderSource(bundle: Bundle = .main) throws -> String {
        if let url = bundle.url(forResource: "AquariumShaders", withExtension: "metal") {
            return try String(contentsOf: url, encoding: .utf8)
        }
        throw NSError(domain: "MetalAquarium", code: 4, userInfo: [NSLocalizedDescriptionKey: "Could not locate AquariumShaders.metal in app bundle"])
    }
}

/// Interactive MTKView subclass that forwards clicks with normalized 0..1 coordinates.
final class InteractiveAquariumMTKView: MTKView {
    var onNormalizedClick: ((CGPoint) -> Void)?

    override func mouseDown(with event: NSEvent) {
        let local = convert(event.locationInWindow, from: nil)
        guard bounds.width > 0, bounds.height > 0 else { return }
        // Convert AppKit bottom-left origin to top-left 0..1 normalized space
        let nx = max(0, min(1, local.x / bounds.width))
        let ny = max(0, min(1, 1.0 - (local.y / bounds.height)))
        onNormalizedClick?(CGPoint(x: nx, y: ny))
    }
}

/// 60 FPS Apple Metal renderer for the MOPy Fish aquarium.
final class MetalAquariumRenderer: NSObject, MTKViewDelegate {
    private let pipelines: MetalPipelines
    private let textureLoader: MTKTextureLoader
    private let textureCache = NSCache<NSString, MTLTexture>()
    private weak var brain: MopyFishBrain?

    private let startTime = CACurrentMediaTime()
    private var lastFrameTime = CACurrentMediaTime()
    private var rippleCenter = SIMD2<Float>(0.5, 0.5)
    private var rippleStartTime: Double = -10.0
    private var currentNightAmount: Float = 0.0

    private struct AmbientBubble {
        var x: Float
        var y: Float
        var radius: Float
        var speed: Float
        var phase: Float
    }
    private var ambientBubbles: [AmbientBubble] = []

    init?(view: MTKView, brain: MopyFishBrain) {
        guard let device = view.device ?? MTLCreateSystemDefaultDevice() else { return nil }
        view.device = device
        view.colorPixelFormat = .bgra8Unorm
        view.clearColor = MTLClearColor(red: 0, green: 0.02, blue: 0.05, alpha: 1)
        view.preferredFramesPerSecond = 60
        view.isPaused = false
        view.enableSetNeedsDisplay = false

        do {
            let source = try MetalPipelines.loadShaderSource()
            self.pipelines = try MetalPipelines.build(
                device: device,
                pixelFormat: view.colorPixelFormat,
                shaderSource: source
            )
        } catch {
            NSLog("MetalAquariumRenderer init error: %@", error.localizedDescription)
            return nil
        }

        self.textureLoader = MTKTextureLoader(device: device)
        self.textureCache.countLimit = 120
        self.brain = brain
        super.init()

        // Seed 28 smooth GPU micro-bubbles
        for i in 0..<28 {
            ambientBubbles.append(AmbientBubble(
                x: Float.random(in: 0.05...0.95),
                y: Float.random(in: 0.05...1.05),
                radius: Float.random(in: 0.004...0.011),
                speed: Float.random(in: 0.05...0.14),
                phase: Float(i) * 0.7
            ))
        }
    }

    func triggerRipple(at normalizedPoint: CGPoint) {
        rippleCenter = SIMD2<Float>(Float(normalizedPoint.x), Float(normalizedPoint.y))
        rippleStartTime = CACurrentMediaTime()
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let brain,
              let drawable = view.currentDrawable,
              let passDesc = view.currentRenderPassDescriptor,
              let cmdBuf = pipelines.commandQueue.makeCommandBuffer(),
              let enc = cmdBuf.makeRenderCommandEncoder(descriptor: passDesc) else {
            return
        }

        let now = CACurrentMediaTime()
        let dt = Float(min(0.05, max(0.001, now - lastFrameTime)))
        lastFrameTime = now
        let elapsed = Float(now - startTime)
        let rippleAge: Float = rippleStartTime > 0 ? Float(now - rippleStartTime) : -1.0

        let drawableW = max(1.0, Float(view.drawableSize.width))
        let drawableH = max(1.0, Float(view.drawableSize.height))
        let aspect = drawableW / drawableH

        // Snapshot @MainActor brain properties safely (draw runs on main thread for MTKView)
        let snapshot = MainActor.assumeIsolated {
            (
                frameNumber: brain.currentFrameNumber,
                prevFrameNumber: brain.previousFrameNumber,
                frameImage: brain.currentFrameImage,
                prevFrameImage: brain.previousFrameImage,
                frameTimestamp: brain.lastFrameTimestamp,
                fishOffset: brain.fishOffset,
                flippedX: brain.isFlippedHorizontally,
                isDead: brain.state.health <= 0.01,
                isSleeping: brain.state.isSleeping,
                cleanliness: Float(brain.state.cleanliness),
                fishHueDegrees: Float(brain.state.fishHueDegrees),
                fishSaturation: Float(brain.state.fishSaturation),
                renderMode: brain.state.renderMode,
                tankmates: brain.tankmateSnapshots,
                mood: brain.mood,
                tempF: brain.state.temperatureF,
                hasPlant: brain.hasPlant,
                hasBubbles: brain.hasBubbles,
                hasThermometer: brain.hasThermometer,
                hasShell: brain.hasShell,
                hasChest: brain.hasChest,
                bubbleIdx: brain.bubbleFrameIndex,
                causticsEnabled: brain.state.metalCausticsEnabled,
                flakes: brain.flakes,
                hearts: brain.hearts
            )
        }

        // Smooth day <-> moonlit sleep lighting transition
        let targetNight: Float = snapshot.isSleeping ? 1.0 : 0.0
        currentNightAmount += (targetNight - currentNightAmount) * min(1.0, dt * 3.5)

        // 1. Water Backdrop + God Rays + Caustics + Interactive Click Ripple + Sleep Moonlight
        let tempNorm = Float(max(-1.0, min(1.0, (snapshot.tempF - 72.5) / 10.0)))
        var waterU = WaterUniformsGPU(
            resolution: SIMD2<Float>(drawableW, drawableH),
            time: elapsed,
            causticsEnabled: snapshot.causticsEnabled ? 1.0 : 0.0,
            rippleCenter: rippleCenter,
            rippleAge: rippleAge,
            temperatureNorm: tempNorm,
            nightAmount: currentNightAmount,
            cleanliness: snapshot.cleanliness
        )
        enc.setRenderPipelineState(pipelines.backdropPipeline)
        enc.setFragmentBytes(&waterU, length: MemoryLayout<WaterUniformsGPU>.stride, index: 0)
        enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)

        // 2. Aquarium Sprites (Bubbles -> Lava Rock & Plant -> Parrot Fish -> Thermometer)
        enc.setRenderPipelineState(pipelines.spritePipeline)
        enc.setFragmentSamplerState(pipelines.linearSampler, index: 0)

        let causticsAmt: Float = snapshot.causticsEnabled ? 0.34 : 0.0

        if snapshot.hasBubbles,
           let bubTex = loadCachedTexture(key: "sprite_BUB\(snapshot.bubbleIdx)", imageProvider: {
               MainActor.assumeIsolated { brain.loadSprite(named: "BUB\(snapshot.bubbleIdx)") }
           }) {
            let h: Float = 0.62
            let w = h * (Float(bubTex.width) / max(1, Float(bubTex.height))) / aspect
            drawSprite(
                enc: enc,
                texture: bubTex,
                center: SIMD2<Float>(0.15, 0.58),
                size: SIMD2<Float>(w, h),
                keyLow: 0.04,
                keyHigh: 0.20,
                opacity: 0.90,
                caustics: 0.0,
                time: elapsed,
                rippleAge: rippleAge
            )
        }

        if snapshot.hasPlant,
           let plantTex = loadCachedTexture(key: "sprite_PLANT", imageProvider: {
               MainActor.assumeIsolated { brain.loadSprite(named: "PLANT") }
           }) {
            let h: Float = 0.54
            let w = h * (Float(plantTex.width) / max(1, Float(plantTex.height))) / aspect
            drawSprite(
                enc: enc,
                texture: plantTex,
                center: SIMD2<Float>(0.17, 0.76),
                size: SIMD2<Float>(w, h),
                keyLow: 0.0,
                keyHigh: 0.0,
                opacity: 1.0,
                caustics: causticsAmt * 0.75,
                time: elapsed,
                rippleAge: rippleAge
            )
        }

        if snapshot.hasChest,
           let chestTex = loadCachedTexture(key: "sprite_CHEST", imageProvider: {
               MainActor.assumeIsolated { brain.loadSprite(named: "CHEST") }
           }) {
            let h: Float = 0.24
            let w = h * (Float(chestTex.width) / max(1, Float(chestTex.height))) / aspect
            drawSprite(
                enc: enc,
                texture: chestTex,
                center: SIMD2<Float>(0.53, 0.86),
                size: SIMD2<Float>(w, h),
                keyLow: 0.0,
                keyHigh: 0.0,
                opacity: 1.0,
                caustics: causticsAmt * 0.70,
                time: elapsed,
                rippleAge: rippleAge
            )
        }

        if snapshot.hasShell,
           let shellTex = loadCachedTexture(key: "sprite_SHELL", imageProvider: {
               MainActor.assumeIsolated { brain.loadSprite(named: "SHELL") }
           }) {
            let h: Float = 0.21
            let w = h * (Float(shellTex.width) / max(1, Float(shellTex.height))) / aspect
            drawSprite(
                enc: enc,
                texture: shellTex,
                center: SIMD2<Float>(0.76, 0.87),
                size: SIMD2<Float>(w, h),
                keyLow: 0.0,
                keyHigh: 0.0,
                opacity: 1.0,
                caustics: causticsAmt * 0.70,
                time: elapsed,
                rippleAge: rippleAge
            )
        }

        if snapshot.renderMode == .classic4KMetal {
            let drawFishPass: (
                _ currImg: NSImage?,
                _ prevImg: NSImage?,
                _ currNum: Int,
                _ prevNum: Int,
                _ ts: CFTimeInterval,
                _ offset: CGSize,
                _ scaleMul: Float,
                _ hueDeg: Float,
                _ satScale: Float,
                _ isFlippedX: Bool,
                _ isFlippedY: Bool,
                _ tint: SIMD4<Float>,
                _ opacity: Float
            ) -> Void = { currImg, prevImg, currNum, prevNum, ts, offset, scaleMul, hueDeg, satScale, isFlippedX, isFlippedY, tint, opacity in
                guard let currImg,
                      let currTex = self.loadCachedTexture(key: "frame_\(currNum)", imageProvider: { currImg }) else {
                    return
                }
                let prevTex = (prevImg.flatMap { img in
                    self.loadCachedTexture(key: "frame_\(prevNum)", imageProvider: { img })
                }) ?? currTex

                let baseSize: Float = 0.66 * scaleMul
                let texAspect = Float(currTex.width) / max(1, Float(currTex.height))
                let h = aspect >= 1.0 ? baseSize : baseSize * aspect
                let w = h * texAspect / aspect

                let cx = 0.5 + Float(offset.width) / max(320.0, Float(view.bounds.width))
                let cy = 0.5 + Float(offset.height) / max(240.0, Float(view.bounds.height))

                let frameDuration = (snapshot.mood == .sluggish || snapshot.isSleeping)
                    ? MopyFishBrain.baseFrameInterval * 2.0
                    : MopyFishBrain.baseFrameInterval
                let blend = Float(max(0.0, min(1.0, (now - ts) / frameDuration)))
                let hueRad = hueDeg * .pi / 180.0

                var u = SpriteUniformsGPU(
                    center: SIMD2<Float>(cx, cy),
                    size: SIMD2<Float>(w, h),
                    flipX: isFlippedX ? -1.0 : 1.0,
                    flipY: isFlippedY ? -1.0 : 1.0,
                    keyLow: 0.035,
                    keyHigh: 0.145,
                    opacity: opacity,
                    causticsAmount: causticsAmt * (1.0 - self.currentNightAmount * 0.55),
                    time: elapsed,
                    rippleAge: rippleAge,
                    rippleCenter: self.rippleCenter,
                    frameBlend: blend,
                    waveAmount: isFlippedY ? 0.0 : (snapshot.isSleeping ? 0.35 : 1.0),
                    tintColor: tint,
                    colorParams: SIMD4<Float>(hueRad, satScale, 0.72, 0.32)
                )
                enc.setRenderPipelineState(self.pipelines.fishBlendPipeline)
                enc.setVertexBytes(&u, length: MemoryLayout<SpriteUniformsGPU>.stride, index: 0)
                enc.setFragmentBytes(&u, length: MemoryLayout<SpriteUniformsGPU>.stride, index: 0)
                enc.setFragmentTexture(prevTex, index: 0)
                enc.setFragmentTexture(currTex, index: 1)
                enc.setFragmentSamplerState(self.pipelines.linearSampler, index: 0)
                enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
                enc.setRenderPipelineState(self.pipelines.spritePipeline)
            }

            let sleepTint = snapshot.isSleeping ? SIMD4<Float>(0.55, 0.68, 0.96, 0.42) : SIMD4<Float>(1.0, 1.0, 1.0, 0.0)

            // Background tankmates
            for mate in snapshot.tankmates where mate.depthLayer < 0 {
                drawFishPass(
                    mate.currentFrameImage, mate.previousFrameImage,
                    mate.currentFrameNumber, mate.previousFrameNumber,
                    mate.lastFrameTimestamp, mate.offset,
                    mate.scale, mate.hueDegrees, mate.saturationScale,
                    false, false, sleepTint, 0.94
                )
            }

            // Main Hero Fish (MOPy)
            let tint: SIMD4<Float>
            switch snapshot.mood {
            case .sleeping:
                tint = SIMD4<Float>(0.55, 0.68, 0.96, 0.42)
            case .sluggish, .sleepy:
                tint = SIMD4<Float>(0.68, 0.88, 1.05, 0.30)
            case .sick, .deceased:
                tint = SIMD4<Float>(0.65, 0.72, 0.68, 0.45)
            case .playful:
                tint = SIMD4<Float>(1.12, 1.02, 1.08, 0.22)
            default:
                tint = SIMD4<Float>(1.0, 1.0, 1.0, 0.0)
            }

            drawFishPass(
                snapshot.frameImage, snapshot.prevFrameImage,
                snapshot.frameNumber, snapshot.prevFrameNumber,
                snapshot.frameTimestamp, snapshot.fishOffset,
                1.0, snapshot.fishHueDegrees, snapshot.fishSaturation,
                snapshot.flippedX, snapshot.isDead, tint, 1.0
            )

            // Foreground tankmates
            for mate in snapshot.tankmates where mate.depthLayer >= 0 {
                drawFishPass(
                    mate.currentFrameImage, mate.previousFrameImage,
                    mate.currentFrameNumber, mate.previousFrameNumber,
                    mate.lastFrameTimestamp, mate.offset,
                    mate.scale, mate.hueDegrees, mate.saturationScale,
                    false, false, sleepTint, 0.98
                )
            }
        }

        if snapshot.hasThermometer,
           let thermTex = loadCachedTexture(key: "sprite_THERM", imageProvider: {
               MainActor.assumeIsolated { brain.loadSprite(named: "THERM") }
           }) {
            let h: Float = 0.48
            let w = h * (Float(thermTex.width) / max(1, Float(thermTex.height))) / aspect
            drawSprite(
                enc: enc,
                texture: thermTex,
                center: SIMD2<Float>(0.92, 0.55),
                size: SIMD2<Float>(w, h),
                keyLow: 0.0,
                keyHigh: 0.0,
                opacity: 0.98,
                caustics: 0.0,
                time: elapsed,
                rippleAge: rippleAge
            )
        }

        // 3. Instanced GPU Particles (Ambient Micro-Bubbles + Food Flakes + SDF Hearts)
        var instances: [ParticleInstanceGPU] = []
        instances.reserveCapacity(ambientBubbles.count + snapshot.flakes.count + snapshot.hearts.count)

        if snapshot.causticsEnabled {
            for i in ambientBubbles.indices {
                ambientBubbles[i].y -= ambientBubbles[i].speed * dt
                if ambientBubbles[i].y < -0.04 {
                    ambientBubbles[i].y = 1.04
                    ambientBubbles[i].x = Float.random(in: 0.05...0.95)
                }
                let b = ambientBubbles[i]
                let wobbleX = sin(elapsed * 2.2 + b.phase) * 0.008
                let rY = b.radius * 2.0
                let rX = rY / aspect
                instances.append(ParticleInstanceGPU(
                    center: SIMD2<Float>(b.x + wobbleX, b.y),
                    size: SIMD2<Float>(rX, rY),
                    color: SIMD4<Float>(0.62, 0.90, 1.0, 0.50),
                    kind: 0.0,
                    phase: b.phase
                ))
            }
        }

        for flake in snapshot.flakes {
            let szY = Float(flake.size) / max(240.0, Float(view.bounds.height)) * 1.9
            let szX = szY / aspect
            instances.append(ParticleInstanceGPU(
                center: SIMD2<Float>(Float(flake.x), Float(flake.y)),
                size: SIMD2<Float>(szX, szY),
                color: flake.isHeartFood
                    ? SIMD4<Float>(1.0, 0.36, 0.62, 0.95)
                    : SIMD4<Float>(0.96, 0.52, 0.26, 0.95),
                kind: flake.isHeartFood ? 2.0 : 1.0,
                phase: 0.0
            ))
        }

        for heart in snapshot.hearts {
            let szY: Float = 0.065
            let szX = szY / aspect
            instances.append(ParticleInstanceGPU(
                center: SIMD2<Float>(Float(heart.x), Float(heart.y)),
                size: SIMD2<Float>(szX, szY),
                color: SIMD4<Float>(1.0, 0.32, 0.60, Float(heart.opacity)),
                kind: 2.0,
                phase: 0.0
            ))
        }

        if !instances.isEmpty {
            enc.setRenderPipelineState(pipelines.particlePipeline)
            instances.withUnsafeBytes { rawBuf in
                if let baseAddr = rawBuf.baseAddress {
                    enc.setVertexBytes(baseAddr, length: rawBuf.count, index: 0)
                    enc.drawPrimitives(
                        type: .triangleStrip,
                        vertexStart: 0,
                        vertexCount: 4,
                        instanceCount: instances.count
                    )
                }
            }
        }

        enc.endEncoding()
        cmdBuf.present(drawable)
        cmdBuf.commit()
    }

    private func drawSprite(
        enc: MTLRenderCommandEncoder,
        texture: MTLTexture,
        center: SIMD2<Float>,
        size: SIMD2<Float>,
        flipX: Float = 1.0,
        flipY: Float = 1.0,
        keyLow: Float,
        keyHigh: Float,
        opacity: Float,
        caustics: Float,
        time: Float,
        rippleAge: Float,
        tint: SIMD4<Float> = SIMD4<Float>(1, 1, 1, 0)
    ) {
        var u = SpriteUniformsGPU(
            center: center,
            size: size,
            flipX: flipX,
            flipY: flipY,
            keyLow: keyLow,
            keyHigh: keyHigh,
            opacity: opacity,
            causticsAmount: caustics,
            time: time,
            rippleAge: rippleAge,
            rippleCenter: rippleCenter,
            frameBlend: 1.0,
            waveAmount: 0.0,
            tintColor: tint,
            colorParams: SIMD4<Float>(0, 1, 0, 0)
        )
        enc.setVertexBytes(&u, length: MemoryLayout<SpriteUniformsGPU>.stride, index: 0)
        enc.setFragmentBytes(&u, length: MemoryLayout<SpriteUniformsGPU>.stride, index: 0)
        enc.setFragmentTexture(texture, index: 0)
        enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
    }

    private func loadCachedTexture(key: String, imageProvider: () -> NSImage?) -> MTLTexture? {
        let nsKey = key as NSString
        if let cached = textureCache.object(forKey: nsKey) {
            return cached
        }
        guard let nsImage = imageProvider(),
              let tex = Self.makeTexture(from: nsImage, using: textureLoader) else {
            return nil
        }
        textureCache.setObject(tex, forKey: nsKey)
        return tex
    }

    /// Normalizes any NSImage (including 8-bit indexed-palette PNGs) into 32-bit RGBA before uploading to Metal.
    static func makeTexture(from nsImage: NSImage, using loader: MTKTextureLoader) -> MTLTexture? {
        guard let srcCG = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }
        let width = srcCG.width
        let height = srcCG.height
        guard width > 0, height > 0 else { return nil }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return nil
        }
        ctx.clear(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.draw(srcCG, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let rgbaCG = ctx.makeImage() else { return nil }

        let options: [MTKTextureLoader.Option: Any] = [
            .SRGB: false,
            .textureUsage: NSNumber(value: MTLTextureUsage.shaderRead.rawValue),
            .textureStorageMode: NSNumber(value: MTLStorageMode.shared.rawValue)
        ]
        return try? loader.newTexture(cgImage: rgbaCG, options: options)
    }
}

struct MetalAquariumView: NSViewRepresentable {
    @ObservedObject var brain: MopyFishBrain

    final class Coordinator {
        var renderer: MetalAquariumRenderer?
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> InteractiveAquariumMTKView {
        let view = InteractiveAquariumMTKView(frame: .zero, device: MTLCreateSystemDefaultDevice())
        let renderer = MetalAquariumRenderer(view: view, brain: brain)
        context.coordinator.renderer = renderer
        view.delegate = renderer
        view.onNormalizedClick = { [weak brain, weak renderer] point in
            renderer?.triggerRipple(at: point)
            Task { @MainActor in
                brain?.handleTankClick(normalizedPoint: point)
            }
        }
        return view
    }

    func updateNSView(_ nsView: InteractiveAquariumMTKView, context: Context) {}
}
