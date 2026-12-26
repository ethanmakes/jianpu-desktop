import AppKit
import Carbon
import Combine
import JianpuCore
import SwiftUI

final class SearchPanel: NSPanel {
    var onCancel: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
    }

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 || event.keyCode == 36 || event.keyCode == 76 {
            onCancel?()
            return
        }
        super.keyDown(with: event)
    }
}

@MainActor
final class SearchViewModel: ObservableObject {
    @Published var query: String = ""
    @Published var focusTrigger: Int = 0
}

@MainActor
final class SearchWindowController: NSObject, NSWindowDelegate {
    private let appState: AppState
    private let inputSourceManager: InputSourceManager
    private let viewModel = SearchViewModel()
    private let panel: SearchPanel
    private let visualEffectView = NSVisualEffectView()

    private var isOpen = false
    private var suppressionGeneration: UInt64 = 0
    private var previousApp: NSRunningApplication?
    private var previousInputSource: TISInputSource?
    private var cancellables = Set<AnyCancellable>()

    var onVisibilityChanged: ((Bool) -> Void)?

    private static let panelSize = NSSize(width: 440, height: 156)

    init(appState: AppState, inputSourceManager: InputSourceManager) {
        self.appState = appState
        self.inputSourceManager = inputSourceManager
        self.panel = SearchPanel(contentRect: NSRect(origin: .zero, size: Self.panelSize))
        super.init()

        let container = NSView(frame: NSRect(origin: .zero, size: Self.panelSize))
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor.clear.cgColor

        visualEffectView.material = .hudWindow
        visualEffectView.blendingMode = .behindWindow
        visualEffectView.state = .active
        visualEffectView.wantsLayer = true
        visualEffectView.layer?.cornerRadius = 14
        visualEffectView.layer?.masksToBounds = true
        visualEffectView.translatesAutoresizingMaskIntoConstraints = false

        let hostingView = NSHostingView(
            rootView: SearchView(
                appState: appState,
                viewModel: viewModel,
                onDismiss: { [weak self] in
                    self?.closeAndRestore()
                }
            )
        )
        hostingView.translatesAutoresizingMaskIntoConstraints = false
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor

        container.addSubview(visualEffectView)
        container.addSubview(hostingView)

        NSLayoutConstraint.activate([
            visualEffectView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            visualEffectView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            visualEffectView.topAnchor.constraint(equalTo: container.topAnchor),
            visualEffectView.bottomAnchor.constraint(equalTo: container.bottomAnchor),

            hostingView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            hostingView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            hostingView.topAnchor.constraint(equalTo: container.topAnchor),
            hostingView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])

        panel.contentView = container
        panel.delegate = self
        panel.onCancel = { [weak self] in
            self?.closeAndRestore()
        }

        appState.$themeSelection
            .combineLatest(appState.$systemIsDark)
            .receive(on: RunLoop.main)
            .sink { [weak self] _, _ in
                self?.syncBackdrop()
            }
            .store(in: &cancellables)
        syncBackdrop()
    }

    private func syncBackdrop() {
        let isGlass = appState.resolvedTheme.isGlass
        visualEffectView.isHidden = !isGlass
    }

    func toggle() {
        if isOpen {
            closeAndRestore()
        } else {
            open()
        }
    }

    func open() {
        if isOpen {
            panel.makeKeyAndOrderFront(nil)
            viewModel.focusTrigger += 1
            return
        }

        // 1. Record frontmost application before activating self
        let front = NSWorkspace.shared.frontmostApplication
        if front?.bundleIdentifier != Bundle.main.bundleIdentifier {
            previousApp = front
        } else {
            previousApp = nil
        }

        // 2. Record current input source & suppress auto-hide while searching
        suppressionGeneration &+= 1
        previousInputSource = inputSourceManager.captureCurrentInputSource()
        inputSourceManager.setSuppressedForSearch(true)

        // 3. Reset query and position panel on active screen
        viewModel.query = ""
        positionPanel()
        syncBackdrop()

        isOpen = true
        onVisibilityChanged?(true)
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)

        // 4. Force ASCII input mode for Shuangpin search so IME doesn't hijack pinyin typing
        if !appState.currentScheme.isWubi {
            inputSourceManager.switchToASCIICapableInputSource()
            viewModel.focusTrigger += 1
        }
    }

    func closeAndRestore() {
        guard isOpen else { return }
        isOpen = false
        onVisibilityChanged?(false)

        // Never call NSApp.hide(nil) — that would hide the floating overlay panel too!
        panel.orderOut(nil)

        let savedSource = previousInputSource
        let savedApp = previousApp
        previousInputSource = nil
        previousApp = nil

        inputSourceManager.restoreInputSource(savedSource)

        // Return focus to the previously active application
        savedApp?.activate()

        // Release suppression slightly after TIS notification settles (guarded against rapid reopen)
        let generation = suppressionGeneration
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
            guard let self, self.suppressionGeneration == generation, !self.isOpen else { return }
            self.inputSourceManager.setSuppressedForSearch(false)
            self.inputSourceManager.reevaluateCurrentInputSource()
        }
    }

    private func positionPanel() {
        let mouseLocation = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        let vf = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let size = Self.panelSize
        let x = round(vf.midX - size.width / 2)
        let y = round(vf.minY + vf.height * 0.62 - size.height / 2)
        panel.setFrame(NSRect(origin: NSPoint(x: x, y: y), size: size), display: true)
    }

    func windowDidResignKey(_ notification: Notification) {
        if isOpen {
            closeAndRestore()
        }
    }
}
