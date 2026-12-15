import CoreGraphics

/// Which screen a lock covers: the screen with the pointer. When the user
/// chooses Lock Screen & Keyboard in Wool's menu, the pointer is on that menu,
/// so the lock covers the screen where the user clicked. For a deep link, it
/// covers the screen where the user works.
public enum ScreenChoice {
    /// The index of the screen that has the pointer, from the frames of the
    /// screens in AppKit's screen coordinates, where y grows upward.
    ///
    /// - A frame has the pointer as `NSMouseInRect` says for an unflipped
    ///   rectangle: its left and top edges are in it, and its right and bottom
    ///   edges are not. So where two screens touch, only one has the pointer.
    /// - If no frame has the pointer, the screen is the frame that is nearest
    ///   to the pointer.
    /// - Of two frames with an equal claim, the first one is the screen.
    /// - With no frames, there is no screen.
    public static func index(for pointer: CGPoint, in frames: [CGRect]) -> Int? {
        if let index = frames.firstIndex(where: { contains($0, pointer) }) {
            return index
        }

        return frames.indices.min {
            distanceSquared(from: pointer, to: frames[$0])
                < distanceSquared(from: pointer, to: frames[$1])
        }
    }

    /// Whether `frame` has the pointer, as `NSMouseInRect(pointer, frame,
    /// false)` says: x from the left edge up to the right edge, and y above the
    /// bottom edge up to the top edge. A frame with no area has no pointer.
    public static func contains(_ frame: CGRect, _ pointer: CGPoint) -> Bool {
        let origin = frame.origin
        let size = frame.size

        return origin.x <= pointer.x && pointer.x < origin.x + size.width
            && origin.y < pointer.y && pointer.y <= origin.y + size.height
    }

    /// The square of the distance from the pointer to the nearest point of
    /// `frame`, edges included: 0 when the pointer is on the frame.
    static func distanceSquared(from pointer: CGPoint, to frame: CGRect) -> CGFloat {
        let horizontal = max(frame.minX - pointer.x, 0, pointer.x - frame.maxX)
        let vertical = max(frame.minY - pointer.y, 0, pointer.y - frame.maxY)
        return horizontal * horizontal + vertical * vertical
    }
}
