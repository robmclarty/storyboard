import AppKit
import Metal
import QuartzCore
import StudioCore

/// Pictures drawn away from the screen: the filmstrip's frames, and whole windows when nothing is being shown.
public enum Still {
    /// Draws `scenery` at `size` points. Gives nil only when there's no GPU to draw with.
    public static func image(of scenery: Scenery, size: CGSize, pixels: Double) -> CGImage? {
        guard let renderer = Renderer.shared else { return nil }
        var held = scenery
        held.heldTime = scenery.heldTime ?? Motion.drawnTime
        let width = Int((size.width * pixels).rounded()), height = Int((size.height * pixels).rounded())
        guard let target = renderer.texture(width: width, height: height), let canvas = renderer.canvas(width: width, height: height),
              let buffer = renderer.queue.makeCommandBuffer() else { return nil }
        renderer.draw(Motion(held).picture(in: size, pixels: pixels), into: target, through: canvas, with: buffer)
        buffer.commit()
        buffer.waitUntilCompleted()
        return read(target, alpha: .noneSkipFirst)
    }

    /// A view and the land behind it, put together without the window server. A locked Mac composites
    /// nothing, and a build machine may have no display at all.
    @MainActor
    public static func image(of view: NSView, pixels: Double) -> CGImage? {
        guard let renderer = Renderer.shared, let layer = view.layer, let surface = view.land, let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let width = Int((view.bounds.width * pixels).rounded()), height = Int((view.bounds.height * pixels).rounded())
        guard let land = image(of: surface.scenery, size: surface.bounds.size, pixels: pixels) else { return nil }
        guard let target = renderer.texture(width: width, height: height) else { return nil }

        // Everything but the land, over nothing.
        surface.isHidden = true
        defer { surface.isHidden = false }
        view.displayIfNeeded()
        CATransaction.flush()
        let compositor = CARenderer(mtlTexture: target, options: [kCARendererColorSpace: space, kCARendererMetalCommandQueue: renderer.queue])
        let holder = CALayer()
        holder.bounds = CGRect(x: 0, y: 0, width: width, height: height)
        holder.anchorPoint = .zero
        holder.sublayerTransform = CATransform3DMakeScale(pixels, pixels, 1)
        let parent = layer.superlayer, place = parent?.sublayers?.firstIndex(of: layer)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        holder.addSublayer(layer)
        compositor.layer = holder
        compositor.bounds = holder.bounds
        CATransaction.commit()
        CATransaction.flush()
        compositor.beginFrame(atTime: CACurrentMediaTime(), timeStamp: nil)
        compositor.addUpdate(compositor.bounds)
        compositor.render()
        compositor.endFrame()
        if let buffer = renderer.queue.makeCommandBuffer() {
            buffer.commit()
            buffer.waitUntilCompleted()
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let parent, let place { parent.insertSublayer(layer, at: UInt32(place)) }
        CATransaction.commit()

        guard let front = read(target, alpha: .premultipliedFirst),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        let whole = CGRect(x: 0, y: 0, width: width, height: height)
        context.draw(land, in: whole)
        // The compositor's first row is the bottom one.
        context.translateBy(x: 0, y: whole.height)
        context.scaleBy(x: 1, y: -1)
        context.draw(front, in: whole)
        return context.makeImage()
    }

    private static func read(_ texture: MTLTexture, alpha: CGImageAlphaInfo) -> CGImage? {
        let width = texture.width, height = texture.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        texture.getBytes(&bytes, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        guard let data = CGDataProvider(data: Data(bytes) as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
            bitmapInfo: CGBitmapInfo(rawValue: alpha.rawValue | CGBitmapInfo.byteOrder32Little.rawValue), provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent
        )
    }
}

extension NSView {
    /// The land behind what this view shows, if it has one.
    @MainActor public var land: WorldSurface? { first(WorldSurface.self) }

    private func first<T: NSView>(_ kind: T.Type) -> T? {
        if let found = self as? T { return found }
        for view in subviews { if let found = view.first(kind) { return found } }
        return nil
    }
}
