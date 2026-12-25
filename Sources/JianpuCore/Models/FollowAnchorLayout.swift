import CoreGraphics
import Foundation

public struct ScreenBounds: Sendable, Equatable {
    public let frame: CGRect
    public let visibleFrame: CGRect

    public init(frame: CGRect, visibleFrame: CGRect) {
        self.frame = frame
        self.visibleFrame = visibleFrame
    }
}

public enum FollowAnchorLayout {
    /// Converts a CoreGraphics / Accessibility rect (origin at primary display top-left, Y downward)
    /// into AppKit global screen coordinates (origin at primary display bottom-left, Y upward).
    public static func cgRectToAppKit(_ cgRect: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        CGRect(
            x: cgRect.origin.x,
            y: primaryScreenHeight - cgRect.origin.y - cgRect.size.height,
            width: cgRect.size.width,
            height: cgRect.size.height
        )
    }

    /// Selects the screen that owns the given anchor rect (by center containment, max overlap, or nearest distance).
    public static func targetScreen(for anchorAppKitRect: CGRect, screens: [ScreenBounds]) -> ScreenBounds? {
        guard !screens.isEmpty else { return nil }
        let center = CGPoint(x: anchorAppKitRect.midX, y: anchorAppKitRect.midY)

        if let containing = screens.first(where: { $0.frame.contains(center) }) {
            return containing
        }

        var bestOverlap: (screen: ScreenBounds, area: CGFloat)?
        for screen in screens {
            let inter = screen.frame.intersection(anchorAppKitRect)
            if !inter.isNull && !inter.isEmpty {
                let area = inter.width * inter.height
                if bestOverlap == nil || area > bestOverlap!.area {
                    bestOverlap = (screen, area)
                }
            }
        }
        if let bestOverlap {
            return bestOverlap.screen
        }

        return screens.min { a, b in
            distanceSquared(from: center, to: a.frame) < distanceSquared(from: center, to: b.frame)
        }
    }

    /// Computes a clamped overlay origin on the target screen's visibleFrame.
    /// Places the panel above the anchor by `verticalOffset` (avoiding IME candidate bar);
    /// flips below if there isn't enough room above, and guarantees zero cross-screen overflow.
    public static func computeOverlayOrigin(
        anchorAppKitRect: CGRect,
        panelSize: CGSize,
        targetVisibleFrame: CGRect,
        verticalOffset: CGFloat,
        edgeMargin: CGFloat = 10
    ) -> CGPoint {
        let minX = targetVisibleFrame.minX + edgeMargin
        let maxX = max(minX, targetVisibleFrame.maxX - panelSize.width - edgeMargin)
        let idealX = anchorAppKitRect.midX - panelSize.width / 2
        let clampedX = min(max(idealX, minX), maxX)

        let minY = targetVisibleFrame.minY + edgeMargin
        let maxY = max(minY, targetVisibleFrame.maxY - panelSize.height - edgeMargin)

        let aboveY = anchorAppKitRect.maxY + verticalOffset
        let belowY = anchorAppKitRect.minY - verticalOffset - panelSize.height

        let chosenY: CGFloat
        if aboveY <= maxY {
            chosenY = max(aboveY, minY)
        } else if belowY >= minY {
            chosenY = min(belowY, maxY)
        } else {
            // Neither side fits cleanly without clamping; pick the side with more vertical space.
            let spaceAbove = targetVisibleFrame.maxY - anchorAppKitRect.maxY
            let spaceBelow = anchorAppKitRect.minY - targetVisibleFrame.minY
            chosenY = spaceAbove >= spaceBelow ? maxY : minY
        }

        return CGPoint(x: round(clampedX), y: round(chosenY))
    }

    private static func distanceSquared(from point: CGPoint, to rect: CGRect) -> CGFloat {
        let clampedX = min(max(point.x, rect.minX), rect.maxX)
        let clampedY = min(max(point.y, rect.minY), rect.maxY)
        let dx = point.x - clampedX
        let dy = point.y - clampedY
        return dx * dx + dy * dy
    }
}
