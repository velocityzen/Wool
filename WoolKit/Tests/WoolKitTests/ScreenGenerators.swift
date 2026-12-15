import CoreGraphics
import Foundation
import HegelTesting

// The screens, pointers and coordinates that ScreenChoiceProperties draws,
// and its oracles.

// MARK: - Generators

/// Sizes of real displays in points, often, and any other size up to 8K.
let screenSizes: Gen<CGSize> = .oneOf(
    .element(of: [
        CGSize(width: 1728, height: 1117), CGSize(width: 2560, height: 1440),
        CGSize(width: 1920, height: 1080), CGSize(width: 1440, height: 900),
        CGSize(width: 1512, height: 982), CGSize(width: 3008, height: 1692),
        CGSize(width: 1024, height: 768),
    ]),
    Hegel.zip(Gen<Int>.integer(in: 640...7680), Gen<Int>.integer(in: 480...4320))
        .map { CGSize(width: Double($0), height: Double($1)) }
)

/// The side of an earlier screen that a new screen touches.
enum Side: CaseIterable, Sendable {
    case left, right, above, below
}

/// Screens as macOS arranges them: the first one at (0, 0), as the screen
/// with the menu bar is, and each other one touching an earlier one along a
/// part of an edge. No two overlap: a screen that would overlap is left out.
func drawScreens(_ tc: TestCase, count: ClosedRange<Int> = 1...4) throws -> [CGRect] {
    let count = try tc.draw(.integer(in: count), named: "screens")
    var frames = [CGRect(origin: .zero, size: try tc.draw(screenSizes, named: "size 0"))]

    for step in 1..<max(count, 1) {
        let size = try tc.draw(screenSizes, named: "size \(step)")
        let neighbor = frames[
            try tc.draw(.integer(in: 0...(frames.count - 1)), named: "next to \(step)")
        ]
        let side = try tc.draw(.element(of: Side.allCases), named: "side \(step)")

        let origin: CGPoint
        switch side {
            case .left, .right:
                let bottom = try drawOffset(
                    tc,
                    step,
                    along: neighbor.minY,
                    neighbor.maxY,
                    length: size.height
                )
                origin = CGPoint(
                    x: side == .left ? neighbor.minX - size.width : neighbor.maxX,
                    y: bottom
                )
            case .above, .below:
                let left = try drawOffset(
                    tc,
                    step,
                    along: neighbor.minX,
                    neighbor.maxX,
                    length: size.width
                )
                origin = CGPoint(
                    x: left,
                    y: side == .below ? neighbor.minY - size.height : neighbor.maxY
                )
        }

        let frame = CGRect(origin: origin, size: size)
        if frames.allSatisfy({ !overlaps($0, frame) }) {
            frames.append(frame)
        }
    }
    return frames
}

/// Where a new screen starts along an edge from `start` to `end`, so that
/// the two screens share a part of that edge: one of their ends aligned, or
/// centered, or any offset that leaves a shared part.
func drawOffset(
    _ tc: TestCase,
    _ step: Int,
    along start: CGFloat,
    _ end: CGFloat,
    length: CGFloat
) throws -> CGFloat {
    let aligned = [start, end - length, (start + end - length) / 2]
    let lowest = Int(start - length) + 1
    let highest = Int(end) - 1
    return try tc.draw(
        .oneOf(
            .element(of: aligned),
            Gen<Int>.integer(in: lowest...highest).map { CGFloat($0) }
        ),
        named: "offset \(step)"
    )
}

/// Whether two frames share an area, not only an edge.
func overlaps(_ first: CGRect, _ second: CGRect) -> Bool {
    let width = min(first.maxX, second.maxX) - max(first.minX, second.minX)
    let height = min(first.maxY, second.maxY) - max(first.minY, second.minY)
    return width > 0 && height > 0
}

/// A pointer near the screens: inside one, on an edge or a corner of one, or
/// anywhere in a box around them all, which can be between screens or far
/// from them. AppKit gives the pointer in fractions of a point.
func drawPointer(_ tc: TestCase, near frames: [CGRect]) throws -> CGPoint {
    let frame = frames[
        try tc.draw(.integer(in: 0...(frames.count - 1)), named: "screen of the pointer")
    ]
    let place = try tc.draw(.element(of: ["inside", "edge", "corner", "around"]), named: "place")

    switch place {
        case "inside":
            return CGPoint(
                x: try tc.draw(.double(in: frame.minX...frame.maxX), named: "x"),
                y: try tc.draw(.double(in: frame.minY...frame.maxY), named: "y")
            )

        case "edge":
            let edge = try tc.draw(.element(of: ["left", "right", "bottom", "top"]), named: "edge")
            switch edge {
                case "left", "right":
                    let along = try tc.draw(.double(in: frame.minY...frame.maxY), named: "y")
                    return CGPoint(x: edge == "left" ? frame.minX : frame.maxX, y: along)
                default:
                    let along = try tc.draw(.double(in: frame.minX...frame.maxX), named: "x")
                    return CGPoint(x: along, y: edge == "bottom" ? frame.minY : frame.maxY)
            }

        case "corner":
            return try tc.draw(
                .element(of: [
                    CGPoint(x: frame.minX, y: frame.minY), CGPoint(x: frame.maxX, y: frame.minY),
                    CGPoint(x: frame.minX, y: frame.maxY), CGPoint(x: frame.maxX, y: frame.maxY),
                ]),
                named: "corner"
            )

        default:
            let all = frames.dropFirst().reduce(frames[0]) { $0.union($1) }.insetBy(
                dx: -3000,
                dy: -3000
            )
            return CGPoint(
                x: try tc.draw(.double(in: all.minX...all.maxX), named: "x"),
                y: try tc.draw(.double(in: all.minY...all.maxY), named: "y")
            )
    }
}

/// Coordinates for the edge rule: whole points, fractions, values near 0, and
/// any finite `Double`.
let coordinates: Gen<Double> = .oneOf(
    Gen<Int>.integer(in: -4000...4000).map { Double($0) },
    .double(in: -10000...10000),
    .element(of: [0, -0.0, 0.5, -0.5, 1, -1, .leastNonzeroMagnitude]),
    .double(allowNaN: false, allowInfinity: false)
)

/// Lengths for the edge rule: a screen's, most often, then small ones, none,
/// and negative ones, which no screen has but a `CGRect` can.
let lengths: Gen<Double> = {
    let screen = Gen<Int>.integer(in: 1...8000).map { Double($0) }
    return .oneOf(
        screen,
        screen,
        screen,
        .element(of: [0, -0.0, 1, 0.5, -1, -1440]),
        .double(in: -10000...10000),
        .double(allowNaN: false, allowInfinity: false)
    )
}()

/// `value`, or the next `Double` above or below it.
func nearby(_ value: Double) -> Gen<Double> {
    .element(of: [value, value, value.nextUp, value.nextDown])
}

/// A pointer's coordinate on one axis of a frame that goes from `start` to
/// `end`: at an end or one `Double` from it, most often, then between the
/// ends, or anywhere.
func axis(_ start: Double, _ end: Double) -> Gen<Double> {
    let ends = Gen<Double>.element(of: [start, end]).flatMap(nearby)
    let low = min(start, end)
    let high = max(start, end)
    guard low.isFinite, high.isFinite else { return .oneOf(ends, coordinates) }
    return .oneOf(ends, ends, .double(in: low...high), coordinates)
}

// MARK: - Test oracles

/// The square of the distance from `point` to the nearest point of `frame`,
/// edges included: the point moved into the frame, and the length of the move.
func distanceSquared(_ point: CGPoint, _ frame: CGRect) -> CGFloat {
    let moved = CGPoint(
        x: min(max(point.x, frame.minX), frame.maxX),
        y: min(max(point.y, frame.minY), frame.maxY)
    )
    let horizontal = point.x - moved.x
    let vertical = point.y - moved.y
    return horizontal * horizontal + vertical * vertical
}

/// The frames that AppKit says have the pointer.
func framesWithPointer(_ point: CGPoint, _ frames: [CGRect]) -> [Int] {
    frames.indices.filter { NSMouseInRect(point, frames[$0], false) }
}
