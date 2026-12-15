import CoreGraphics
import Foundation
import HegelTesting
import Testing
import WoolKit

@Suite(.hegel)
struct ScreenChoiceProperties {
    /// A frame has the pointer exactly when `NSMouseInRect`, unflipped, says
    /// so: on every edge and corner, one `Double` away from them, for frames
    /// with no area or a negative size, and anywhere else.
    @Test
    func theEdgeRuleIsAppKits() throws {
        let reaching = ["has the pointer", "does not have the pointer", "on an edge", "no area"]
        try property(reaching: reaching) { tc in
            let frame = CGRect(
                x: try tc.draw(coordinates, named: "x"),
                y: try tc.draw(coordinates, named: "y"),
                width: try tc.draw(lengths, named: "width"),
                height: try tc.draw(lengths, named: "height")
            )
            let leftAndRight: [Double] = [frame.origin.x, frame.origin.x + frame.size.width]
            let bottomAndTop: [Double] = [frame.origin.y, frame.origin.y + frame.size.height]
            let point = CGPoint(
                x: try tc.draw(axis(leftAndRight[0], leftAndRight[1]), named: "pointer x"),
                y: try tc.draw(axis(bottomAndTop[0], bottomAndTop[1]), named: "pointer y")
            )
            if leftAndRight.contains(point.x) || bottomAndTop.contains(point.y) {
                try tc.event("on an edge")
            }

            let appKit = NSMouseInRect(point, frame, false)
            try tc.event(appKit ? "has the pointer" : "does not have the pointer")
            if frame.size.width <= 0 || frame.size.height <= 0 {
                try tc.event("no area")
            }
            #expect(ScreenChoice.contains(frame, point) == appKit)
        }
    }

    /// The screen is the first one that has the pointer. If none has it, the
    /// screen is the first of the ones nearest to the pointer.
    ///
    /// Two screens can have one frame, as a mirrored display can, so that two
    /// screens have an equal claim.
    @Test
    func theScreenHasThePointerOrIsNearest() throws {
        let reaching = [
            "a screen has the pointer", "no screen has the pointer", "several screens",
            "two screens have the pointer", "two screens are nearest",
        ]
        try property(reaching: reaching, reachingAfter: ["between screens": 1_000]) { tc in
            var frames = try drawScreens(tc)
            if try tc.draw(.bool(probability: 0.25), named: "mirrored") {
                let copy = frames[
                    try tc.draw(.integer(in: 0...(frames.count - 1)), named: "mirror of")
                ]
                frames.insert(
                    copy,
                    at: try tc.draw(.integer(in: 0...frames.count), named: "mirror at")
                )
            }
            let pointer = try drawPointer(tc, near: frames)
            tc.note("frames: \(frames)")
            if frames.count > 1 {
                try tc.event("several screens")
            }

            let index = try #require(ScreenChoice.index(for: pointer, in: frames))
            #expect(frames.indices.contains(index))

            let withPointer = framesWithPointer(pointer, frames)
            if let first = withPointer.first {
                try tc.event("a screen has the pointer")
                if withPointer.count > 1 {
                    try tc.event("two screens have the pointer")
                }
                #expect(index == first)
                return
            }

            try tc.event("no screen has the pointer")
            let distances = frames.map { distanceSquared(pointer, $0) }
            let nearest = distances.min()!
            if distances.filter({ $0 == nearest }).count > 1 {
                try tc.event("two screens are nearest")
            }
            #expect(distances[index] == nearest)
            #expect(distances[..<index].allSatisfy { $0 > nearest })

            let all = frames.dropFirst().reduce(frames[0]) { $0.union($1) }
            if all.contains(pointer) && nearest > 0 {
                try tc.event("between screens")
            }
        }
    }

    /// Where two screens touch, only one has the pointer: of a left and a
    /// right screen, the right one, and of a lower and an upper screen, the
    /// lower one. The order of the screens does not change which one.
    @Test
    func whereScreensTouchOneHasThePointer() throws {
        try property(reaching: ["side by side", "one above the other"]) { tc in
            let first = CGRect(origin: .zero, size: try tc.draw(screenSizes, named: "first"))
            let size = try tc.draw(screenSizes, named: "second")
            let sideBySide = try tc.draw(.bool(), named: "side by side")

            let second: CGRect
            let pointer: CGPoint
            if sideBySide {
                try tc.event("side by side")
                let bottom = try drawOffset(
                    tc,
                    1,
                    along: first.minY,
                    first.maxY,
                    length: size.height
                )
                second = CGRect(origin: CGPoint(x: first.maxX, y: bottom), size: size)
                let shared: ClosedRange<Double> =
                    max(first.minY, second.minY)...min(first.maxY, second.maxY)
                // Above the shared part's bottom: there, neither screen has the
                // pointer by its bottom edge.
                let along = try tc.draw(.double(in: shared, excludeLowerBound: true), named: "y")
                pointer = CGPoint(x: first.maxX, y: along)
            } else {
                try tc.event("one above the other")
                let left = try drawOffset(tc, 1, along: first.minX, first.maxX, length: size.width)
                second = CGRect(origin: CGPoint(x: left, y: first.maxY), size: size)
                let shared: ClosedRange<Double> =
                    max(first.minX, second.minX)...min(first.maxX, second.maxX)
                // Left of the shared part's right end: there, neither screen
                // has the pointer by its right edge.
                let along = try tc.draw(.double(in: shared, excludeUpperBound: true), named: "x")
                pointer = CGPoint(x: along, y: first.maxY)
            }

            // The right screen, or the lower one.
            let expected = sideBySide ? second : first
            let swapped = try tc.draw(.bool(), named: "second screen first")
            let frames = swapped ? [second, first] : [first, second]

            #expect(frames.filter { ScreenChoice.contains($0, pointer) } == [expected])
            let index = try #require(ScreenChoice.index(for: pointer, in: frames))
            #expect(frames[index] == expected)
        }
    }

    /// When one screen has the pointer, or one screen is nearer than every
    /// other, the order of the screens does not change the choice.
    @Test
    func theOrderOfTheScreensDoesNotMatter() throws {
        try property(reaching: [
            "several screens", "one screen has the pointer", "one screen is nearest",
        ]) { tc in
            let frames = try drawScreens(tc, count: 2...4)
            let pointer = try drawPointer(tc, near: frames)
            if frames.count > 1 {
                try tc.event("several screens")
            }

            let distances = frames.map { distanceSquared(pointer, $0) }
            let nearest = distances.min()!
            let withPointer = framesWithPointer(pointer, frames)
            if withPointer.count == 1 {
                try tc.event("one screen has the pointer")
            } else if withPointer.isEmpty && distances.filter({ $0 == nearest }).count == 1 {
                try tc.event("one screen is nearest")
            } else {
                return
            }

            // A permutation of the screens, from a key drawn for each one.
            let keys = try tc.draw(
                .array(of: Gen<Int>.integer(in: 0...1000), count: frames.count...frames.count),
                named: "order"
            )
            let shuffled = frames.indices.sorted { (keys[$0], $0) < (keys[$1], $1) }.map {
                frames[$0]
            }

            let index = try #require(ScreenChoice.index(for: pointer, in: frames))
            let shuffledIndex = try #require(ScreenChoice.index(for: pointer, in: shuffled))
            #expect(shuffled[shuffledIndex] == frames[index])
        }
    }

    /// With no screens, there is no screen to lock, wherever the pointer is.
    @Test
    func noScreensNoChoice() throws {
        try property { tc in
            let pointer = CGPoint(
                x: try tc.draw(coordinates, named: "x"),
                y: try tc.draw(coordinates, named: "y")
            )
            #expect(ScreenChoice.index(for: pointer, in: []) == nil)
        }
    }
}
