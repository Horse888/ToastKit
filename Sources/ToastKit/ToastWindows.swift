//
//  ToastWindows.swift
//  ToastKit
//

@preconcurrency import SwiftUI

#if os(iOS)
    import UIKit
#elseif os(macOS)
    import AppKit
#endif

@MainActor
struct ToastInteractiveFramePreferenceKey: PreferenceKey {
    static var defaultValue: [CGRect] = []

    static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) {
        value.append(contentsOf: nextValue())
    }
}

private struct ToastPresentationHeightKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

private struct ToastPlacementKey: EnvironmentKey {
    static let defaultValue = ToastPlacement.top
}

private struct ToastPresentationIDKey: EnvironmentKey {
    static let defaultValue: UInt64 = 0
}

private struct ToastInteractionKey: EnvironmentKey {
    static let defaultValue = ToastInteraction.standard
}

private struct ToastHasAutomaticDismissalKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    var toastPresentationHeight: CGFloat {
        get { self[ToastPresentationHeightKey.self] }
        set { self[ToastPresentationHeightKey.self] = newValue }
    }

    var toastPlacement: ToastPlacement {
        get { self[ToastPlacementKey.self] }
        set { self[ToastPlacementKey.self] = newValue }
    }

    var toastPresentationID: UInt64 {
        get { self[ToastPresentationIDKey.self] }
        set { self[ToastPresentationIDKey.self] = newValue }
    }

    var toastInteraction: ToastInteraction {
        get { self[ToastInteractionKey.self] }
        set { self[ToastInteractionKey.self] = newValue }
    }

    var toastHasAutomaticDismissal: Bool {
        get { self[ToastHasAutomaticDismissalKey.self] }
        set { self[ToastHasAutomaticDismissalKey.self] = newValue }
    }
}

#if os(iOS)
final class ToastWindow: UIWindow {
    var passesThroughBackground = true
    var interactiveFrames: [CGRect] = [] {
        didSet {
            expandedInteractiveFrames = interactiveFrames.map { frame in
                frame.insetBy(dx: -16, dy: -16)
            }
        }
    }
    private var expandedInteractiveFrames: [CGRect] = []
    private weak var previousKeyWindow: UIWindow?

    override var canBecomeKey: Bool {
        !passesThroughBackground
    }

    override init(windowScene: UIWindowScene) {
        super.init(windowScene: windowScene)

        frame = windowScene.coordinateSpace.bounds
        windowLevel = .alert + 1
        backgroundColor = .clear
        isHidden = true
        isUserInteractionEnabled = false
    }

    static func bestAvailableScene() -> UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let activeScenes = scenes.filter { $0.activationState == .foregroundActive }

        return activeScenes.first(where: { scene in
            scene.windows.contains(where: \.isKeyWindow)
        })
            ?? activeScenes.first
            ?? scenes.first(where: { $0.activationState == .foregroundInactive })
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        if let windowScene {
            frame = windowScene.coordinateSpace.bounds
        }
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hitView = super.hitTest(point, with: event)

        guard passesThroughBackground else {
            return hitView
        }

        if expandedInteractiveFrames.contains(where: { $0.contains(point) }) {
            return hitView
        }

        return nil
    }

    required init?(coder _: NSCoder) {
        return nil
    }

    var hasPresentedContent: Bool {
        rootViewController != nil
    }

    func present<Content: View>(host: Content, isModal: Bool) -> Bool {
        let controller = UIHostingController(rootView: host)
        controller.view.backgroundColor = .clear
        rootViewController = controller
        isUserInteractionEnabled = true
        passesThroughBackground = !isModal
        alpha = 1

        if isModal {
            if !isKeyWindow {
                previousKeyWindow = windowScene?.windows.first(where: { candidate in
                    candidate !== self && candidate.isKeyWindow
                })
            }
            makeKeyAndVisible()
        } else {
            restorePreviousKeyWindow()
            isHidden = false
        }

        return true
    }

    func hidePresentedContent() {
        rootViewController = nil
        isHidden = true
        isUserInteractionEnabled = false
        passesThroughBackground = true
        interactiveFrames = []
        restorePreviousKeyWindow()
    }

    private func restorePreviousKeyWindow() {
        guard let previousKeyWindow else {
            return
        }

        if previousKeyWindow.windowScene === windowScene, !previousKeyWindow.isHidden {
            previousKeyWindow.makeKey()
        }

        self.previousKeyWindow = nil
    }
}
#elseif os(macOS)
final class ToastWindow: NSWindow {
    var passesThroughBackground = true {
        didSet {
            hostingView?.passesThroughBackground = passesThroughBackground
        }
    }
    var interactiveFrames: [CGRect] = [] {
        didSet {
            hostingView?.interactiveFrames = interactiveFrames
        }
    }
    private var hostingView: ToastHostingView?
    private var isPresentingContent = false
    private weak var parentToastWindow: NSWindow?
    private var parentWindowObservationTokens: [NSObjectProtocol] = []
    private var isFrameSyncScheduled = false
    private weak var previousKeyWindow: NSWindow?

    override var canBecomeKey: Bool {
        !passesThroughBackground
    }

    override var canBecomeMain: Bool {
        false
    }

    init(parentWindow: NSWindow) {
        super.init(
            contentRect: parentWindow.frame,
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )

        level = .floating
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        collectionBehavior = [.fullScreenAuxiliary]
        isReleasedWhenClosed = false
        attachIfNeeded(to: parentWindow)
    }

    var hasPresentedContent: Bool {
        isPresentingContent
    }

    func present<Content: View>(host: Content, isModal: Bool) -> Bool {
        guard let parentWindow = Self.bestAvailableParentWindow() else {
            return false
        }

        attachIfNeeded(to: parentWindow)

        let hostingView = reusableHostingView()
        hostingView.rootView = AnyView(host)
        hostingView.passesThroughBackground = !isModal
        hostingView.interactiveFrames = interactiveFrames
        hostingView.frame = contentLayoutRect
        isPresentingContent = true
        scheduleFrameSyncToParentWindow()
        alphaValue = 1

        parentWindow.addChildWindow(self, ordered: .above)

        if isModal {
            if !isKeyWindow {
                previousKeyWindow = NSApp.keyWindow === self ? nil : NSApp.keyWindow
            }
            makeKeyAndOrderFront(nil)
        } else {
            restorePreviousKeyWindow()
            orderFront(nil)
        }

        return true
    }

    func hidePresentedContent() {
        isPresentingContent = false
        hostingView?.rootView = AnyView(EmptyView())
        passesThroughBackground = true
        interactiveFrames = []
        removeParentWindowObservers()

        if let parentToastWindow {
            parentToastWindow.removeChildWindow(self)
        }

        orderOut(nil)
        restorePreviousKeyWindow()
    }

    static func bestAvailableParentWindow() -> NSWindow? {
        guard NSApp.isActive else {
            return nil
        }

        let windows = NSApp.windows.filter { candidate in
            !(candidate is ToastWindow)
                && candidate.canBecomeMain
                && candidate.isVisible
                && !candidate.isMiniaturized
        }

        return [NSApp.keyWindow, NSApp.mainWindow]
            .compactMap { $0 }
            .first(where: { candidate in
                windows.contains(where: { $0 === candidate })
            })
            ?? windows.first
    }

    func attachIfNeeded(to parentWindow: NSWindow?) {
        guard parentToastWindow !== parentWindow else {
            if parentWindowObservationTokens.isEmpty {
                observeParentWindow(parentWindow)
            }
            scheduleFrameSyncToParentWindow()
            return
        }

        if let parentToastWindow {
            parentToastWindow.removeChildWindow(self)
        }

        parentToastWindow = parentWindow
        observeParentWindow(parentWindow)
        scheduleFrameSyncToParentWindow()
    }

    private func observeParentWindow(_ parentWindow: NSWindow?) {
        removeParentWindowObservers()

        guard let parentWindow else {
            return
        }

        let notificationCenter = NotificationCenter.default
        let notifications: [Notification.Name] = [
            NSWindow.didMoveNotification,
            NSWindow.didResizeNotification,
            NSWindow.didChangeScreenNotification,
            NSWindow.didEnterFullScreenNotification,
            NSWindow.didExitFullScreenNotification,
            NSWindow.willCloseNotification,
        ]

        parentWindowObservationTokens = notifications.map { name in
            notificationCenter.addObserver(forName: name, object: parentWindow, queue: .main) { [weak self] notification in
                let isClosing = notification.name == NSWindow.willCloseNotification
                Task { @MainActor in
                    guard let self else {
                        return
                    }

                    if isClosing {
                        ToastKit.presentationWindowDidBecomeUnavailable()
                    } else {
                        self.scheduleFrameSyncToParentWindow()
                    }
                }
            }
        }
    }

    private func removeParentWindowObservers() {
        let notificationCenter = NotificationCenter.default
        parentWindowObservationTokens.forEach(notificationCenter.removeObserver)
        parentWindowObservationTokens = []
    }

    private func reusableHostingView() -> ToastHostingView {
        if let hostingView {
            return hostingView
        }

        let hostingView = ToastHostingView(rootView: AnyView(EmptyView()))
        hostingView.sizingOptions = []
        hostingView.frame = contentLayoutRect
        hostingView.autoresizingMask = [.width, .height]
        self.hostingView = hostingView
        contentView = hostingView
        return hostingView
    }

    private func scheduleFrameSyncToParentWindow() {
        guard isPresentingContent, !isFrameSyncScheduled else {
            return
        }

        isFrameSyncScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            isFrameSyncScheduled = false
            syncFrameToParentWindow()
        }
    }

    private func syncFrameToParentWindow() {
        guard isPresentingContent, let parentToastWindow else {
            return
        }

        let targetFrame = parentToastWindow.frame

        if frame != targetFrame {
            setFrame(targetFrame, display: false)
        }
    }

    private func restorePreviousKeyWindow() {
        guard let previousKeyWindow else {
            return
        }

        if previousKeyWindow.isVisible {
            previousKeyWindow.makeKey()
        }

        self.previousKeyWindow = nil
    }

    deinit {
        parentWindowObservationTokens.forEach(NotificationCenter.default.removeObserver)
    }
}

private final class ToastHostingView: NSHostingView<AnyView> {
    var passesThroughBackground = true
    var interactiveFrames: [CGRect] = [] {
        didSet {
            expandedInteractiveFrames = interactiveFrames.map { frame in
                frame.insetBy(dx: -16, dy: -16)
            }
        }
    }
    private var expandedInteractiveFrames: [CGRect] = []

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard passesThroughBackground else {
            return super.hitTest(point)
        }

        guard expandedInteractiveFrames.contains(where: { $0.contains(point) }) else {
            return nil
        }

        return super.hitTest(point)
    }
}
#endif
