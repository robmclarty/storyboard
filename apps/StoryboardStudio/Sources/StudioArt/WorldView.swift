import AppKit
import Metal
import QuartzCore
import SwiftUI

/// The land behind every screen.
///
/// It draws only while something in it is moving and the window can be seen. The rest of the time
/// the last frame stays up and costs nothing.
public struct WorldView: NSViewRepresentable {
    let scenery: Scenery
    let level: @MainActor () -> (level: Double, arrived: Double)
    let log: FrameLog?

    /// `level` is read once a frame, straight from the audio thread's latest, so the hills never wait for anything else.
    public init(_ scenery: Scenery, log: FrameLog? = nil, level: @escaping @MainActor () -> (level: Double, arrived: Double) = { (0, 0) }) {
        self.scenery = scenery
        self.log = log
        self.level = level
    }

    public func makeNSView(context: Context) -> WorldSurface { WorldSurface(scenery, log: log, level: level) }

    public func updateNSView(_ view: WorldSurface, context: Context) {
        view.level = level
        view.show(scenery)
    }
}

/// The Metal layer the land is drawn in, and the clock that draws it.
public final class WorldSurface: NSView, @preconcurrency CAMetalDisplayLinkDelegate {
    var level: @MainActor () -> (level: Double, arrived: Double)
    private let renderer = Renderer.shared
    private let log: FrameLog?
    private var motion: Motion
    private var link: CAMetalDisplayLink?
    private var canvas: MTLTexture?
    private var last: CFTimeInterval = 0
    private var frame_ = 0
    private var heard = 0.0
    private var observers: [NSObjectProtocol] = []

    init(_ scenery: Scenery, log: FrameLog?, level: @escaping @MainActor () -> (level: Double, arrived: Double)) {
        motion = Motion(scenery)
        self.level = level
        self.log = log
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .duringViewResize
        setAccessibilityElement(false)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("Not used") }

    isolated deinit {
        link?.invalidate()
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    private var metal: CAMetalLayer? { layer as? CAMetalLayer }
    /// What it's showing now.
    var scenery: Scenery { motion.scenery }

    public override func makeBackingLayer() -> CALayer {
        let layer = CAMetalLayer()
        layer.device = renderer?.device
        layer.pixelFormat = Renderer.format
        layer.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        layer.framebufferOnly = true
        layer.isOpaque = true
        layer.maximumDrawableCount = 3
        layer.allowsNextDrawableTimeout = true
        // What shows until the first frame, and if there's no GPU to draw one.
        layer.backgroundColor = CGColor(srgbRed: 12 / 255, green: 27 / 255, blue: 42 / 255, alpha: 1)
        return layer
    }

    public override var isOpaque: Bool { true }
    /// The land is scenery. Clicks go to whatever is on it.
    public override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(_ scenery: Scenery) {
        guard scenery != motion.scenery else { return }
        motion.show(scenery)
        wake()
    }

    // MARK: Waking and resting

    public override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        unlink()
        guard let window else { return }
        observers.append(NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.wake() }
        })
        fitLayer()
        wake()
    }

    /// The clock. It brings a drawable along with each turn, so no frame waits for one. Asking the layer for it can hold up
    /// the main thread for a whole refresh, and for a second once the window is covered.
    private func linked(to metal: CAMetalLayer) -> CAMetalDisplayLink {
        if let link { return link }
        let link = CAMetalDisplayLink(metalLayer: metal)
        link.delegate = self
        // A frame takes about half a refresh to draw, so it doesn't need the two the link would leave for it.
        link.preferredFrameLatency = 1
        link.isPaused = true
        link.add(to: .main, forMode: .common)
        self.link = link
        return link
    }

    private func unlink() {
        link?.invalidate()
        link = nil
    }

    /// Draws until everything has arrived again, or the window can't be seen.
    private func wake() {
        guard let window, let metal, renderer != nil, !inLiveResize else { return }
        guard window.occlusionState.contains(.visible) || !window.isVisible else {
            link?.isPaused = true
            return
        }
        let link = linked(to: metal)
        // Up to the display's own rate, and half of it when the Mac is saving power.
        let most = Float(window.screen?.maximumFramesPerSecond ?? 60), saving = ProcessInfo.processInfo.isLowPowerModeEnabled
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: saving ? 60 : most, preferred: saving ? 60 : most)
        if link.isPaused {
            last = 0
            link.isPaused = false
        }
    }

    public func metalDisplayLink(_ link: CAMetalDisplayLink, needsUpdate update: CAMetalDisplayLink.Update) {
        guard let window, window.occlusionState.contains(.visible) else { return link.isPaused = true }
        let now = update.targetPresentationTimestamp, isDrawn = draw(into: update.drawable, after: last == 0 ? 1 / 60 : now - last)
        last = now
        // A frame that couldn't be drawn is tried again. Resting on it would leave the one before it up.
        if isDrawn, motion.isStill { link.isPaused = true }
    }

    // MARK: Size

    public override func setFrameSize(_ size: NSSize) {
        super.setFrameSize(size)
        fitLayer()
        if inLiveResize { drawWithWindow() } else { wake() }
    }

    public override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        fitLayer()
        wake()
    }

    public override func viewDidEndLiveResize() {
        super.viewDidEndLiveResize()
        metal?.presentsWithTransaction = false
        wake()
    }

    private func fitLayer() {
        guard let metal, bounds.width > 0, bounds.height > 0 else { return }
        let scale = window?.backingScaleFactor ?? 2
        metal.contentsScale = scale
        let size = CGSize(width: (bounds.width * scale).rounded(), height: (bounds.height * scale).rounded())
        if metal.drawableSize != size { metal.drawableSize = size }
    }

    /// While the window is being dragged to a new size, the frame lands together with the window's edge. The link's frames would
    /// come later, and while there is one the layer refuses to be asked for a drawable, so it's gone until the window is let go.
    private func drawWithWindow() {
        unlink()
        metal?.presentsWithTransaction = true
        draw(into: metal?.nextDrawable(), after: 1 / 60)
    }

    // MARK: Drawing

    /// Whether it got as far as it can: true too when there's nowhere to draw, or nothing to draw with.
    @discardableResult private func draw(into drawable: CAMetalDrawable?, after seconds: Double) -> Bool {
        guard renderer != nil, let metal, metal.drawableSize.width > 0 else { return true }
        let started = CACurrentMediaTime(), voice = level()
        motion.advance(by: seconds, level: voice.level)
        guard let drawable, let buffer = encode(into: drawable.texture, scale: metal.contentsScale) else { return false }
        if let log, let frame = note(voice.arrived, since: started, in: buffer) {
            drawable.addPresentedHandler { shown in
                let time = shown.presentedTime
                log.note(frame) { $0.shown = time; $0.isOnScreen = true }
            }
        }
        if metal.presentsWithTransaction {
            buffer.commit()
            buffer.waitUntilScheduled()
            drawable.present()
        } else {
            buffer.present(drawable)
            buffer.commit()
        }
        return true
    }

    /// The commands that draw what everything has come to.
    private func encode(into target: MTLTexture, scale: Double) -> MTLCommandBuffer? {
        guard let renderer, let buffer = renderer.queue.makeCommandBuffer() else { return nil }
        if canvas?.width != target.width || canvas?.height != target.height { canvas = renderer.canvas(width: target.width, height: target.height) }
        guard let canvas else { return nil }
        renderer.draw(motion.picture(in: bounds.size, pixels: scale), into: target, through: canvas, with: buffer)
        return buffer
    }

    // MARK: Measuring

    /// Notes what this frame took, while there's something measuring, and gives its number.
    private func note(_ arrived: Double, since started: Double, in buffer: MTLCommandBuffer) -> Int? {
        guard let log, log.isRecording else { return nil }
        frame_ += 1
        let frame = frame_, made = CACurrentMediaTime(), new: Double? = arrived > heard ? arrived : nil, isFirst = last == 0
        heard = max(heard, arrived)
        log.note(frame) { $0.encoding = (made - started) * 1000; $0.heard = new; $0.made = made; $0.isFirst = isFirst }
        buffer.addCompletedHandler { done in
            let drawing = (done.gpuEndTime - done.gpuStartTime) * 1000
            log.note(frame) { $0.drawing = drawing }
        }
        return frame
    }

    /// Goes on drawing while the window can't be seen, as it would for a display of this rate, but into a texture.
    /// What a frame costs can be measured then too. What it gives back stops it.
    public func rehearse(at rate: Double) -> (() -> Void)? {
        guard let log, let metal, let target = renderer?.texture(width: Int(metal.drawableSize.width), height: Int(metal.drawableSize.height)) else { return nil }
        let timer = DispatchSource.makeTimerSource(flags: .strict, queue: .main), scale = metal.contentsScale
        timer.schedule(deadline: .now(), repeating: 1 / rate, leeway: .nanoseconds(0))
        timer.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.link?.isPaused != false else { return }
                guard !self.motion.isStill else { return self.last = 0 }
                let started = CACurrentMediaTime(), voice = self.level()
                defer { self.last = started }
                self.motion.advance(by: self.last == 0 ? 1 / rate : started - self.last, level: voice.level)
                guard let buffer = self.encode(into: target, scale: scale) else { return }
                if let frame = self.note(voice.arrived, since: started, in: buffer) {
                    buffer.addCompletedHandler { done in
                        let time = done.gpuEndTime
                        log.note(frame) { $0.shown = time }
                    }
                }
                buffer.commit()
            }
        }
        timer.resume()
        return { timer.cancel() }
    }
}
