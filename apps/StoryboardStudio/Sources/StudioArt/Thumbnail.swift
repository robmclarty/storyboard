import StudioCore
import SwiftUI

/// The filmstrip's frames: each scene as it's drawn full size, made once and kept.
@MainActor
public final class Thumbnails {
    private struct Key: Hashable {
        let role: Role, setting: String, figure: String, object: String?
    }

    private var made: [Key: CGImage] = [:]

    public init() {}

    /// The scene at half its size, which a filmstrip frame shrinks from.
    public func image(of story: Story) -> CGImage? {
        let key = Key(role: story.role, setting: "\(story.setting)", figure: "\(story.figure)", object: story.object?.symbol)
        if let image = made[key] { return image }
        let size = CGSize(width: 1200, height: 820), pose = Pose(story.role)
        guard let land = Still.image(of: Scenery(pose: pose, setting: story.setting), size: size, pixels: 0.75) else { return nil }
        // The third frame leaves the shield out. At this size it would hide the lake.
        let picture = ZStack {
            Image(decorative: land, scale: 0.75)
            if story.role != .boundaries { SceneProps(story, size: size, horizon: pose.fade.to, isStill: true) }
        }
        let renderer = ImageRenderer(content: picture.frame(width: size.width, height: size.height))
        renderer.scale = 0.5
        let image = renderer.cgImage
        made[key] = image
        return image
    }
}
