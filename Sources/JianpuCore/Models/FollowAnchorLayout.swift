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
    /// 1. Places above `anchor + verticalOffset` (or flips below) with normal `edgeMargin`.
    /// 2. On smaller screens, shrinks edge margins first so vertical clearance ≥ minClearance is preserved.
    /// 3. If neither above nor below can clear the IME candidate zone vertically, shifts horizontally to the side.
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

        // Step 1: Standard placement with normal margin and full verticalOffset
        if aboveY <= maxY {
            return CGPoint(x: round(clampedX), y: round(max(aboveY, minY)))
        }
        if belowY >= minY {
            return CGPoint(x: round(clampedX), y: round(min(belowY, maxY)))
        }

        // Step 2: Shrink screen edge margins to 0 to preserve candidate-bar vertical clearance
        let tightMinY = targetVisibleFrame.minY
        let tightMaxY = max(tightMinY, targetVisibleFrame.maxY - panelSize.height)
        let minClearance = min(verticalOffset, 38)

        if anchorAppKitRect.maxY + minClearance <= tightMaxY {
            let y = min(aboveY, tightMaxY)
            return CGPoint(x: round(clampedX), y: round(y))
        }
        if anchorAppKitRect.minY - minClearance - panelSize.height >= tightMinY {
            let y = max(belowY, tightMinY)
            return CGPoint(x: round(clampedX), y: round(y))
        }

        // Step 3: Neither above nor below fits vertically -> shift horizontally beside caret & candidate bar
        let spaceAbove = targetVisibleFrame.maxY - anchorAppKitRect.maxY
        let spaceBelow = anchorAppKitRect.minY - targetVisibleFrame.minY
        let fallbackY = spaceAbove >= spaceBelow ? tightMaxY : tightMinY

        let tightMinX = targetVisibleFrame.minX
        let tightMaxX = max(tightMinX, targetVisibleFrame.maxX - panelSize.width)

        // Candidate bar typically extends ~180–200pt to the right of the caret
        let candidateLeft = anchorAppKitRect.minX - 16
        let candidateRight = anchorAppKitRect.maxX + 190

        // Try placing cleanly to the right of the candidate bar
        if candidateRight <= tightMaxX {
            return CGPoint(x: round(candidateRight), y: round(fallbackY))
        }
        // Try placing cleanly to the left of the caret
        let leftCandidateX = candidateLeft - panelSize.width
        if leftCandidateX >= tightMinX {
            return CGPoint(x: round(leftCandidateX), y: round(fallbackY))
        }

        // Pick whichever horizontal extreme overlaps the candidate zone least
        let leftOverlap = max(0, (tightMinX + panelSize.width) - candidateLeft)
        let rightOverlap = max(0, candidateRight - tightMaxX)
        let chosenX = leftOverlap <= rightOverlap ? tightMinX : tightMaxX

        return CGPoint(x: round(chosenX), y: round(fallbackY))
    }

    private static func distanceSquared(from point: CGPoint, to rect: CGRect) -> CGFloat {
        let clampedX = min(max(point.x, rect.minX), rect.maxX)
        let clampedY = min(max(point.y, rect.minY), rect.maxY)
        let dx = point.x - clampedX
        let dy = point.y - clampedY
        return dx * dx + dy * dy
    }
}
