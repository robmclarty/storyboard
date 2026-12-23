import Foundation
import Metal
import simd

/// Draws a picture of the world. It keeps the shapes that never change on the GPU, so a frame costs
/// the few numbers in its `Picture` and allocates nothing of its own.
///
/// The land is drawn with Metal rather than SwiftUI's Canvas because the voice moves every contour
/// of it on every frame. The app's README has the measurements that decided it.
///
/// Everything it holds is set once and never changed, and Metal's own objects can be used from any thread.
final class Renderer: @unchecked Sendable {
    enum Problem: Error { case noDevice, noBuffer }

    static let format = MTLPixelFormat.bgra8Unorm
    static let samples = 4

    /// One for the app. Compiling the shaders takes a moment, and the system keeps the result for the next start.
    static let shared: Renderer? = try? Renderer()

    let device: MTLDevice
    let queue: MTLCommandQueue
    private let pipelines: [Kind: MTLRenderPipelineState]
    private let stars, seaGlints, moonGlints, fireflies, leaves, trees, blocks: MTLBuffer

    private enum Kind: CaseIterable {
        case sky, sun, fade, contour, ground, cliff, cliffLine, tree, block, lake, star, seaGlint, moonGlint, firefly, aurora, bird, pin, trace

        var functions: (vertex: String, fragment: String) {
            switch self {
            case .sky: ("whole", "sky")
            case .sun: ("whole", "sun")
            case .fade: ("whole", "fade")
            case .contour: ("contourLine", "line")
            case .ground: ("contourFill", "ground")
            case .cliff: ("cliff", "cliffFace")
            case .cliffLine: ("cliffLine", "line")
            case .tree: ("tree", "ground")
            case .block: ("block", "facade")
            case .lake: ("lake", "water")
            case .star: ("star", "speck")
            case .seaGlint: ("seaGlint", "speck")
            case .moonGlint: ("moonGlint", "speck")
            case .firefly: ("firefly", "speck")
            case .aurora: ("aurora", "line")
            case .bird: ("bird", "line")
            case .pin: ("pin", "stem")
            case .trace: ("traceBar", "traceFill")
            }
        }
    }

    init() throws {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { throw Problem.noDevice }
        self.device = device
        self.queue = queue
        let library = try device.makeLibrary(source: worldShaders, options: nil)
        pipelines = try Dictionary(uniqueKeysWithValues: Kind.allCases.map { kind in
            let pipeline = MTLRenderPipelineDescriptor()
            pipeline.vertexFunction = library.makeFunction(name: kind.functions.vertex)
            pipeline.fragmentFunction = library.makeFunction(name: kind.functions.fragment)
            pipeline.rasterSampleCount = Self.samples
            let target = pipeline.colorAttachments[0]!
            target.pixelFormat = Self.format
            target.isBlendingEnabled = kind != .sky
            target.sourceRGBBlendFactor = .sourceAlpha
            target.destinationRGBBlendFactor = .oneMinusSourceAlpha
            target.sourceAlphaBlendFactor = .one
            target.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            return (kind, try device.makeRenderPipelineState(descriptor: pipeline))
        })
        func keep<T: BitwiseCopyable>(_ values: [T]) throws -> MTLBuffer {
            let buffer = values.withUnsafeBytes { bytes in bytes.baseAddress.flatMap { device.makeBuffer(bytes: $0, length: bytes.count, options: .storageModeShared) } }
            guard let buffer else { throw Problem.noBuffer }
            return buffer
        }
        stars = try keep(WorldGeometry.stars)
        seaGlints = try keep(WorldGeometry.seaGlints)
        moonGlints = try keep(WorldGeometry.moonGlints)
        fireflies = try keep(WorldGeometry.fireflies)
        leaves = try keep(WorldGeometry.forest.leaves)
        trees = try keep(WorldGeometry.forest.trees)
        blocks = try keep(WorldGeometry.blocks)
    }

    /// Somewhere to draw that isn't the screen.
    func texture(width: Int, height: Int) -> MTLTexture? {
        let texture = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Self.format, width: max(width, 1), height: max(height, 1), mipmapped: false)
        texture.usage = [.renderTarget, .shaderRead]
        texture.storageMode = .shared
        return device.makeTexture(descriptor: texture)
    }

    /// The four-sample texture a frame is drawn into before it's resolved. It never leaves the GPU's tiles.
    func canvas(width: Int, height: Int) -> MTLTexture? {
        let texture = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Self.format, width: max(width, 1), height: max(height, 1), mipmapped: false)
        texture.textureType = .type2DMultisample
        texture.sampleCount = Self.samples
        texture.usage = .renderTarget
        texture.storageMode = device.supportsFamily(.apple2) ? .memoryless : .private
        return device.makeTexture(descriptor: texture)
    }

    func draw(_ picture: Picture, into target: MTLTexture, through canvas: MTLTexture, with buffer: MTLCommandBuffer) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = canvas
        pass.colorAttachments[0].resolveTexture = target
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .multisampleResolve
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        encode(picture, with: encoder, width: target.width, height: target.height)
        encoder.endEncoding()
    }

    private func encode(_ picture: Picture, with encoder: MTLRenderCommandEncoder, width: Int, height: Int) {
        var frame = picture.frame
        encoder.setVertexBytes(&frame, length: MemoryLayout<Picture.Frame>.stride, index: 0)
        encoder.setFragmentBytes(&frame, length: MemoryLayout<Picture.Frame>.stride, index: 0)
        let weights = frame.weights, map = frame.map, columns = WorldGeometry.columns
        let scenes = weights.y + weights.z + weights.w, isLand = weights.max() > 0.001

        func use(_ kind: Kind) { encoder.setRenderPipelineState(pipelines[kind]!) }
        func quads(_ kind: Kind, _ instances: Int) {
            use(kind)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: instances)
        }
        func specks(_ kind: Kind, _ buffer: MTLBuffer) {
            encoder.setVertexBuffer(buffer, offset: 0, index: 1)
            quads(kind, buffer.length / MemoryLayout<WorldGeometry.Speck>.stride)
        }

        quads(.sky, 1)
        if weights.z + weights.w > 0.001 { specks(.star, stars) }
        if weights.w > 0.001 {
            use(.aurora)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 2 * (columns + 1), instanceCount: 161)
        }
        func shine(_ light: Picture.Sun) {
            var light = light
            // Only the part of the window its glow reaches.
            let reach = max(light.glowTo, light.radius * 1.8) + 2, scale = frame.pixels
            let left = max(Int((light.at.x - reach) * scale), 0), top = max(Int((light.at.y - reach) * scale), 0)
            let right = min(Int((light.at.x + reach) * scale), width), bottom = min(Int((light.at.y + reach) * scale), height)
            guard right > left, bottom > top else { return }
            encoder.setScissorRect(MTLScissorRect(x: left, y: top, width: right - left, height: bottom - top))
            encoder.setFragmentBytes(&light, length: MemoryLayout<Picture.Sun>.stride, index: 1)
            quads(.sun, 1)
        }
        if let sun = picture.sun { shine(sun) }
        if let moon = picture.moon { shine(moon) }
        encoder.setScissorRect(MTLScissorRect(x: 0, y: 0, width: width, height: height))
        if weights.x + weights.y > 0.001 {
            use(.bird)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 34, instanceCount: 5)
        }
        if map > 0.001 { specks(.seaGlint, seaGlints) }

        var layers = picture.layers
        let forest = WorldGeometry.forest.groups
        func plant(_ group: Int) {
            guard scenes > 0.4, frame.trail > 0.001 else { return }
            use(.tree)
            encoder.setVertexBytes(&layers, length: MemoryLayout.size(ofValue: layers), index: 1)
            encoder.setVertexBuffer(leaves, offset: 0, index: 2)
            encoder.setVertexBuffer(trees, offset: 0, index: 3)
            encoder.drawPrimitives(type: .triangle, vertexStart: forest[group].lowerBound, vertexCount: forest[group].count)
        }
        for k in layers.indices where k < 6 ? isLand || map > 0.001 : map > 0.001 {
            var layer = layers[k]
            encoder.setVertexBytes(&layer, length: MemoryLayout<Picture.Layer>.stride, index: 1)
            if layer.map > 0.001 {
                use(.contour)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 2 * (columns + 1), instanceCount: 6)
            }
            use(.ground)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 2 * (columns + 1), instanceCount: 42)
            use(.contour)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 2 * (columns + 1), instanceCount: 42, baseInstance: 6)
            if k == 4 || k == 5 { plant(k - 4) }
        }

        if weights.w > 0.02 {
            quads(.lake, 1)
            specks(.moonGlint, moonGlints)
        }
        if scenes > 0.001 {
            if frame.city > 0.001 {
                encoder.setVertexBuffer(blocks, offset: 0, index: 1)
                quads(.block, blocks.length / MemoryLayout<WorldGeometry.Block>.stride)
            }
            for side in 0...1 {
                use(.cliff)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 222, instanceCount: 1, baseInstance: side)
                use(.cliffLine)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 222, instanceCount: 13, baseInstance: side * 13)
                plant(2 + side * 2)
                plant(3 + side * 2)
            }
        }
        if weights.w > 0.5 { specks(.firefly, fireflies) }
        quads(.fade, 1)

        if picture.standing > 0 {
            var pins = picture.pins
            encoder.setVertexBytes(&pins, length: MemoryLayout<Picture.Pin>.stride * picture.standing, index: 1)
            quads(.pin, picture.standing)
        }
        if let trace = picture.trace, trace.rect.width > 0 {
            let scale = Double(frame.pixels)
            encoder.setViewport(MTLViewport(originX: trace.rect.minX * scale, originY: trace.rect.minY * scale, width: trace.rect.width * scale, height: trace.rect.height * scale, znear: 0, zfar: 1))
            var bars = Bars(size: trace.size, pixels: trace.pixels, time: trace.time, level: trace.level, opacity: trace.opacity)
            encoder.setVertexBytes(&bars, length: MemoryLayout<Bars>.stride, index: 0)
            encoder.setFragmentBytes(&bars, length: MemoryLayout<Bars>.stride, index: 0)
            quads(.trace, 85)
        }
    }

    /// Matches `Trace` in the shaders.
    private struct Bars {
        var size: SIMD2<Float>
        var pixels: Float, time: Float, level: Float, opacity: Float
        var spare = SIMD2<Float>()
    }
}
