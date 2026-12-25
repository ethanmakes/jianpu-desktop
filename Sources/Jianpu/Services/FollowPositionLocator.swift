import AppKit
import ApplicationServices
import JianpuCore

enum AnchorTier {
    case focusedInput
    case frontmostWindow
    case mouseCursor
}

struct LocatedAnchor {
    let origin: CGPoint
    let screenFrame: CGRect
    let tier: AnchorTier
}

@MainActor
enum FollowPositionLocator {
    /// Checks Accessibility permission without showing any system popup.
    static func isAccessibilityTrusted() -> Bool {
        AXIsProcessTrusted()
    }

    /// Triggered ONLY when user explicitly clicks "打开辅助功能设置":
    /// Calls AXIsProcessTrustedWithOptions(prompt: true) once so macOS registers Jianpu in the Accessibility list,
    /// while routine launches and mode checks remain completely silent via AXIsProcessTrusted().
    static func openAccessibilitySettings() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Locates the best overlay origin using 3-tier fallback:
    /// 1. AX focused input caret / element
    /// 2. Frontmost application window
    /// 3. Mouse cursor location
    /// Always converts coordinates using primary display height and clamps strictly within the active screen.
    static func locateOverlayOrigin(panelSize: CGSize, verticalOffset: CGFloat) -> LocatedAnchor {
        let screens = NSScreen.screens
        let primaryHeight = screens.first(where: { $0.frame.origin == .zero })?.frame.height
            ?? screens.first?.frame.height
            ?? 900
        let screenBounds = screens.map { ScreenBounds(frame: $0.frame, visibleFrame: $0.visibleFrame) }

        // Tier 1: Accessibility focused input element (caret bounds first, then element rect)
        if isAccessibilityTrusted(),
           let cgRect = focusedInputCGRect(primaryHeight: primaryHeight, screens: screenBounds) {
            let appKitRect = FollowAnchorLayout.cgRectToAppKit(cgRect, primaryScreenHeight: primaryHeight)
            if let screen = FollowAnchorLayout.targetScreen(for: appKitRect, screens: screenBounds) {
                let origin = FollowAnchorLayout.computeOverlayOrigin(
                    anchorAppKitRect: appKitRect,
                    panelSize: panelSize,
                    targetVisibleFrame: screen.visibleFrame,
                    verticalOffset: verticalOffset
                )
                return LocatedAnchor(origin: origin, screenFrame: screen.frame, tier: .focusedInput)
            }
        }

        // Tier 2: Frontmost application window
        if let windowCG = frontmostWindowCGRect() {
            let windowAppKit = FollowAnchorLayout.cgRectToAppKit(windowCG, primaryScreenHeight: primaryHeight)
            if let screen = FollowAnchorLayout.targetScreen(for: windowAppKit, screens: screenBounds) {
                // Anchor near the lower-center of the active window so the panel appears comfortably in sight
                let anchorY = windowAppKit.minY + min(windowAppKit.height * 0.22, 120)
                let anchorRect = CGRect(x: windowAppKit.midX - 1, y: anchorY, width: 2, height: 2)
                let origin = FollowAnchorLayout.computeOverlayOrigin(
                    anchorAppKitRect: anchorRect,
                    panelSize: panelSize,
                    targetVisibleFrame: screen.visibleFrame,
                    verticalOffset: verticalOffset
                )
                return LocatedAnchor(origin: origin, screenFrame: screen.frame, tier: .frontmostWindow)
            }
        }

        // Tier 3: Mouse cursor fallback
        let mouse = NSEvent.mouseLocation
        let mouseRect = CGRect(x: mouse.x - 1, y: mouse.y - 1, width: 2, height: 2)
        let target = FollowAnchorLayout.targetScreen(for: mouseRect, screens: screenBounds)
            ?? screenBounds.first
            ?? ScreenBounds(
                frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
                visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 875)
            )
        let origin = FollowAnchorLayout.computeOverlayOrigin(
            anchorAppKitRect: mouseRect,
            panelSize: panelSize,
            targetVisibleFrame: target.visibleFrame,
            verticalOffset: verticalOffset
        )
        return LocatedAnchor(origin: origin, screenFrame: target.frame, tier: .mouseCursor)
    }

    // MARK: - Tier 1: AX Focused Input

    private static func focusedInputCGRect(primaryHeight: CGFloat, screens: [ScreenBounds]) -> CGRect? {
        let systemWide = AXUIElementCreateSystemWide()
        var focusedObj: CFTypeRef?
        guard AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &focusedObj) == .success,
              let focusedObj,
              CFGetTypeID(focusedObj) == AXUIElementGetTypeID() else {
            return nil
        }
        let element = unsafeBitCast(focusedObj, to: AXUIElement.self)

        // 1a. Exact caret / selected range bounds (works in native apps, Xcode, Safari, Notes, many editors)
        if let caretRect = caretBoundsForElement(element),
           caretRect.size.height > 0,
           caretRect.size.height < 220,
           !(caretRect.origin == .zero && caretRect.size == .zero) {
            return caretRect
        }

        // 1b. Focused element's own bounding box
        guard let elemRect = elementFrame(element),
              elemRect.size.width > 10,
              elemRect.size.height > 8 else {
            return nil
        }

        // Guard against Electron/WebView returning a giant full-pane container as the focused element:
        // If taller than 320pt, anchor near its lower portion (or fall through to Tier 2/3).
        if elemRect.size.height > 320 {
            let appKitRect = FollowAnchorLayout.cgRectToAppKit(elemRect, primaryScreenHeight: primaryHeight)
            let mouse = NSEvent.mouseLocation
            if appKitRect.contains(mouse) {
                // Mouse is inside the giant editor/chat pane; convert mouse back to a tight CG anchor
                let cgMouseY = primaryHeight - mouse.y
                return CGRect(x: mouse.x - 1, y: cgMouseY - 1, width: 2, height: 2)
            }
            // Otherwise return nil so Tier 2 places it neatly near the lower-center of the active window
            return nil
        }

        return elemRect
    }

    private static func caretBoundsForElement(_ element: AXUIElement) -> CGRect? {
        var rangeValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &rangeValue) == .success,
              let rangeValue else {
            return nil
        }

        var boundsValue: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(
            element,
            kAXBoundsForRangeParameterizedAttribute as CFString,
            rangeValue,
            &boundsValue
        ) == .success,
              let boundsValue,
              CFGetTypeID(boundsValue) == AXValueGetTypeID() else {
            return nil
        }

        var rect = CGRect.zero
        guard AXValueGetValue(boundsValue as! AXValue, .cgRect, &rect) else {
            return nil
        }
        return rect
    }

    private static func elementFrame(_ element: AXUIElement) -> CGRect? {
        var posRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &posRef) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let posRef, let sizeRef,
              CFGetTypeID(posRef) == AXValueGetTypeID(),
              CFGetTypeID(sizeRef) == AXValueGetTypeID() else {
            return nil
        }

        var pos = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(posRef as! AXValue, .cgPoint, &pos),
              AXValueGetValue(sizeRef as! AXValue, .cgSize, &size) else {
            return nil
        }
        return CGRect(origin: pos, size: size)
    }

    // MARK: - Tier 2: Frontmost Window

    private static func frontmostWindowCGRect() -> CGRect? {
        guard let frontApp = NSWorkspace.shared.frontmostApplication,
              frontApp.bundleIdentifier != Bundle.main.bundleIdentifier else {
            return nil
        }
        let pid = frontApp.processIdentifier

        // Try AX focused window first when trusted
        if isAccessibilityTrusted() {
            let appElement = AXUIElementCreateApplication(pid)
            var winObj: CFTypeRef?
            if AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &winObj) == .success,
               let winObj,
               CFGetTypeID(winObj) == AXUIElementGetTypeID() {
                let winElement = unsafeBitCast(winObj, to: AXUIElement.self)
                if let rect = elementFrame(winElement), rect.width > 120, rect.height > 80 {
                    return rect
                }
            }
        }

        // Fallback to CGWindowList (works even without AX support in the target app)
        guard let infoList = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }
        for info in infoList {
            guard let ownerPID = info[kCGWindowOwnerPID as String] as? pid_t,
                  ownerPID == pid,
                  let layer = info[kCGWindowLayer as String] as? Int,
                  layer == 0,
                  let boundsDict = info[kCGWindowBounds as String] as? [String: Any],
                  let rect = CGRect(dictionaryRepresentation: boundsDict as CFDictionary),
                  rect.width > 120,
                  rect.height > 80 else {
                continue
            }
            return rect
        }
        return nil
    }
}
