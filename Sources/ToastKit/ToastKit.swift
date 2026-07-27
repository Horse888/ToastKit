//
//  ToastKit.swift
//  ToastKit
//
//  Created by Dio on 2026/1/11.
//

@preconcurrency import OSLog
import SwiftUI

#if os(iOS)
    import UIKit
#elseif os(macOS)
    import AppKit
#endif

@MainActor
public enum ToastKit {
    private static let logger = Logger(subsystem: "ToastKit", category: "ToastKit")
    private static var style = ToastStyle.default

    private static var window: ToastWindow?
    private static var dismissTask: Task<Void, Never>?
    private static var currentDuration: TimeInterval = 0
    private static var hideAction: ((ToastDismissReason) -> Void)?
    private static var toastInfoStore: ToastInfoStore?
    private static var currentPresentation: ToastPresentation?
    private static var pendingInteractiveFrames: [CGRect]?
    private static var isInteractiveFrameUpdateScheduled = false

    public static func configure(style: ToastStyle) {
        self.style = style
    }

    public static var currentStyle: ToastStyle {
        style
    }

    static func setHideAction(_ action: ((ToastDismissReason) -> Void)?) {
        hideAction = action
    }

    static func setInteractiveFrames(_ frames: [CGRect]) {
        guard pendingInteractiveFrames != frames, window?.interactiveFrames != frames else {
            return
        }

        pendingInteractiveFrames = frames

        guard !isInteractiveFrameUpdateScheduled else {
            return
        }

        isInteractiveFrameUpdateScheduled = true
        DispatchQueue.main.async {
            isInteractiveFrameUpdateScheduled = false

            guard let pendingInteractiveFrames else {
                return
            }

            self.pendingInteractiveFrames = nil

            guard window?.interactiveFrames != pendingInteractiveFrames else {
                return
            }

            window?.interactiveFrames = pendingInteractiveFrames
        }
    }

    public static func show(_ toastInfo: ToastInfo, duration: TimeInterval = 3, isModal: Bool = false) {
        if canUpdatePresentedToast(with: toastInfo, isModal: isModal) {
            dismissTask?.cancel()
            dismissTask = nil
            currentDuration = duration
            withAnimation(.easeInOut(duration: 0.2)) {
                toastInfoStore?.update(to: toastInfo)
            }
            scheduleDismissal(after: duration)
            return
        }

        if canTransitionPresentedToast(with: toastInfo, isModal: isModal) {
            dismissTask?.cancel()
            dismissTask = nil
            currentDuration = duration
            toastInfoStore?.transition(to: toastInfo)
            scheduleDismissal(after: duration)
            return
        }

        let store = ToastInfoStore(toastInfo: toastInfo)
        toastInfoStore = store
        currentPresentation = .toastInfo(isModal: isModal)

        let didPresent = present(duration: duration, isModal: isModal) {
            LiveCommonToast(store: store, style: style)
        }

        if !didPresent {
            toastInfoStore = nil
            currentPresentation = nil
        }
    }

    public static func showError(_ message: String, duration: TimeInterval = 3, isModal: Bool = false) {
        logger.error("Toast error: \(message, privacy: .public)")
        show(ToastInfo(type: .error, msg: message), duration: duration, isModal: isModal)
    }

    public static func show<Content: View>(
        duration: TimeInterval = 3,
        isModal: Bool = false,
        @ViewBuilder content: @escaping () -> Content
    ) {
        toastInfoStore = nil
        currentPresentation = .custom(isModal: isModal)

        let didPresent = present(duration: duration, isModal: isModal, content: content)

        if !didPresent {
            currentPresentation = nil
        }
    }

    @discardableResult
    private static func present<Content: View>(
        duration: TimeInterval,
        isModal: Bool,
        @ViewBuilder content: @escaping () -> Content
    ) -> Bool {
        dismissTask?.cancel()
        dismissTask = nil
        currentDuration = duration

        guard let window = activeWindow() else {
            logger.error("Unable to present toast because no active presentation window is available.")
            return false
        }

        let host = ToastHostView(isModal: isModal, content: content)
        window.present(host: host, isModal: isModal)

        scheduleDismissal(after: duration)
        return true
    }

    public static func hide() {
        hide(reason: .programmatic)
    }

    public static func hide(reason: ToastDismissReason) {
        dismissTask?.cancel()
        dismissTask = nil
        currentDuration = 0

        if let hideAction {
            hideAction(reason)
            return
        }

        finishHide()
    }

    static func finishHide() {
        hideAction = nil
        toastInfoStore = nil
        currentPresentation = nil
        pendingInteractiveFrames = nil
        isInteractiveFrameUpdateScheduled = false

        window?.hidePresentedContent()
    }

    static func pauseDismissalForInteraction() {
        dismissTask?.cancel()
        dismissTask = nil
    }

    static func resumeDismissalAfterInteraction() {
        scheduleDismissal(after: currentDuration)
    }

    private static func scheduleDismissal(after duration: TimeInterval) {
        dismissTask?.cancel()
        dismissTask = nil

        guard duration > 0 else { return }

        dismissTask = Task { @MainActor in
            do {
                try await Task.sleep(for: .seconds(duration))
                try Task.checkCancellation()
                hide(reason: .timeout)
            } catch {
                logger.debug("Toast dismissal task cancelled.")
            }
        }
    }

    private static func activeWindow() -> ToastWindow? {
        #if os(iOS)
        guard let scene = ToastWindow.bestAvailableScene() else {
            window = nil
            return nil
        }

        if let window, window.windowScene === scene {
            return window
        }

        let toastWindow = ToastWindow(windowScene: scene)
        window = toastWindow
        return toastWindow
        #elseif os(macOS)
        let parentWindow = ToastWindow.bestAvailableParentWindow()

        if let window {
            window.attachIfNeeded(to: parentWindow)
            return window
        }

        let toastWindow = ToastWindow(parentWindow: parentWindow)
        window = toastWindow
        return toastWindow
        #endif
    }

    private static func canUpdatePresentedToast(with toastInfo: ToastInfo, isModal: Bool) -> Bool {
        guard let currentPresentation, currentPresentation.isToastInfo, currentPresentation.isModal == isModal else {
            return false
        }

        guard let toastInfoStore, toastInfoStore.toastInfo.type.isSameKind(as: toastInfo.type) else {
            return false
        }

        return window?.hasPresentedContent == true
    }

    private static func canTransitionPresentedToast(with toastInfo: ToastInfo, isModal: Bool) -> Bool {
        guard let currentPresentation, currentPresentation.isToastInfo, currentPresentation.isModal == isModal else {
            return false
        }

        guard let toastInfoStore, !toastInfoStore.toastInfo.type.isSameKind(as: toastInfo.type) else {
            return false
        }

        return window?.hasPresentedContent == true
    }
}

public enum ToastDismissReason: Sendable, Equatable {
    case timeout
    case dragUp
    case dragDown
    case programmatic
}

struct ToastInteractiveTransition: Sendable {
    var dismissalThreshold: CGFloat = 80
    var predictedDismissalThreshold: CGFloat = 160
    var progressDistance: CGFloat = 140
    var maxDownScaleReduction: CGFloat = 0.12
    var maxBlurRadius: CGFloat = 12
    var maxDownOpacityReduction: Double = 0.35

    func progress(for offsetY: CGFloat) -> CGFloat {
        min(abs(offsetY) / progressDistance, 1)
    }

    func scale(for offsetY: CGFloat) -> CGFloat {
        guard offsetY > 0 else { return 1 }
        return 1 - progress(for: offsetY) * maxDownScaleReduction
    }

    func blurRadius(for offsetY: CGFloat) -> CGFloat {
        progress(for: offsetY) * maxBlurRadius
    }

    func opacity(for offsetY: CGFloat) -> Double {
        let progress = progress(for: offsetY)

        if offsetY < 0 {
            return Double(1 - progress)
        }

        return 1 - Double(progress) * maxDownOpacityReduction
    }

    func dismissReason(translationY: CGFloat, predictedTranslationY: CGFloat) -> ToastDismissReason? {
        guard abs(translationY) > dismissalThreshold || abs(predictedTranslationY) > predictedDismissalThreshold else {
            return nil
        }

        return translationY < 0 || predictedTranslationY < 0 ? .dragUp : .dragDown
    }
}

@MainActor
private struct ToastInteractiveFramePreferenceKey: PreferenceKey {
    static var defaultValue: [CGRect] = []

    static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) {
        value.append(contentsOf: nextValue())
    }
}

private struct ToastPresentationHeightKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

private extension EnvironmentValues {
    var toastPresentationHeight: CGFloat {
        get { self[ToastPresentationHeightKey.self] }
        set { self[ToastPresentationHeightKey.self] = newValue }
    }
}

#if os(iOS)
final class ToastWindow: UIWindow {
    var passesThroughBackground = true
    var interactiveFrames: [CGRect] = []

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

        return scenes.first(where: { $0.activationState == .foregroundActive })
            ?? scenes.first(where: { $0.activationState == .foregroundInactive })
            ?? scenes.first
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

        let expandedFrames = interactiveFrames.map { frame in
            frame.insetBy(dx: -16, dy: -16)
        }

        if expandedFrames.contains(where: { $0.contains(point) }) {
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

    func present<Content: View>(host: ToastHostView<Content>, isModal: Bool) {
        let controller = UIHostingController(rootView: host)
        controller.view.backgroundColor = .clear
        rootViewController = controller
        isUserInteractionEnabled = true
        passesThroughBackground = !isModal
        alpha = 1
        isHidden = false
        makeKeyAndVisible()
    }

    func hidePresentedContent() {
        rootViewController = nil
        isHidden = true
        isUserInteractionEnabled = false
        passesThroughBackground = true
        interactiveFrames = []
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
    private var hostingView: ToastHostingViewProtocol?
    private weak var parentToastWindow: NSWindow?
    private var parentWindowObservationTokens: [NSObjectProtocol] = []

    init(parentWindow: NSWindow?) {
        super.init(
            contentRect: parentWindow?.frame ?? NSScreen.main?.frame ?? .zero,
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )

        level = .floating
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isReleasedWhenClosed = false
        attachIfNeeded(to: parentWindow)
    }

    var hasPresentedContent: Bool {
        contentView != nil
    }

    func present<Content: View>(host: ToastHostView<Content>, isModal: Bool) {
        attachIfNeeded(to: Self.bestAvailableParentWindow())
        syncFrameToParentWindow()

        let hostingView = ToastHostingView(rootView: host)
        hostingView.passesThroughBackground = !isModal
        hostingView.interactiveFrames = interactiveFrames
        hostingView.frame = contentLayoutRect
        hostingView.autoresizingMask = [.width, .height]
        self.hostingView = hostingView
        contentView = hostingView
        alphaValue = 1

        if let parentToastWindow {
            parentToastWindow.addChildWindow(self, ordered: .above)
            orderFront(nil)
        } else {
            orderFrontRegardless()
        }
    }

    func hidePresentedContent() {
        contentView = nil
        hostingView = nil
        passesThroughBackground = true
        interactiveFrames = []

        if let parentToastWindow {
            parentToastWindow.removeChildWindow(self)
        }

        orderOut(nil)
    }

    static func bestAvailableParentWindow() -> NSWindow? {
        let windows = NSApp.windows.filter { candidate in
            !(candidate is ToastWindow) && candidate.canBecomeMain
        }

        return [NSApp.keyWindow, NSApp.mainWindow]
            .compactMap { $0 }
            .first(where: { candidate in
                !(candidate is ToastWindow) && candidate.canBecomeMain
            })
            ?? windows.first(where: { $0.isVisible })
            ?? windows.first
    }

    func attachIfNeeded(to parentWindow: NSWindow?) {
        guard parentToastWindow !== parentWindow else {
            syncFrameToParentWindow()
            return
        }

        if let parentToastWindow {
            parentToastWindow.removeChildWindow(self)
        }

        parentToastWindow = parentWindow
        observeParentWindow(parentWindow)
        syncFrameToParentWindow()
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
        ]

        parentWindowObservationTokens = notifications.map { name in
            notificationCenter.addObserver(forName: name, object: parentWindow, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.syncFrameToParentWindow()
                }
            }
        }
    }

    private func removeParentWindowObservers() {
        let notificationCenter = NotificationCenter.default
        parentWindowObservationTokens.forEach(notificationCenter.removeObserver)
        parentWindowObservationTokens = []
    }

    private func syncFrameToParentWindow() {
        let targetFrame = parentToastWindow?.frame ?? NSScreen.main?.frame ?? .zero

        if frame != targetFrame {
            setFrame(targetFrame, display: true)
        }
    }
}

private protocol ToastHostingViewProtocol: AnyObject {
    var passesThroughBackground: Bool { get set }
    var interactiveFrames: [CGRect] { get set }
}

private final class ToastHostingView<Content: View>: NSHostingView<ToastHostView<Content>>, ToastHostingViewProtocol {
    var passesThroughBackground = true
    var interactiveFrames: [CGRect] = []

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard passesThroughBackground else {
            return super.hitTest(point)
        }

        let expandedFrames = interactiveFrames.map { $0.insetBy(dx: -16, dy: -16) }
        guard expandedFrames.contains(where: { $0.contains(point) }) else {
            return nil
        }

        return super.hitTest(point)
    }
}
#endif

struct ToastHostView<Content: View>: View {
    let isModal: Bool
    let content: Content
    @State private var isVisible = false
    @State private var isDismissing = false
    @State private var dismissalOffset: CGFloat = 0
    @State private var dismissalBlurRadius: CGFloat = 0
    @State private var dismissalOpacity = 1.0
    @GestureState private var dragOffset: CGSize = .zero
    @State private var isDragging = false
    private let interactiveTransition = ToastInteractiveTransition()

    init(isModal: Bool, @ViewBuilder content: () -> Content) {
        self.isModal = isModal
        self.content = content()
    }

    private var offsetY: CGFloat {
        dragOffset.height
    }

    private var scale: CGFloat {
        interactiveTransition.scale(for: offsetY)
    }

    private var blurRadius: CGFloat {
        interactiveTransition.blurRadius(for: offsetY)
    }

    private var toastOpacity: Double {
        interactiveTransition.opacity(for: offsetY) * dismissalOpacity
    }

    var body: some View {
        GeometryReader { proxy in
            let presentationOffset = isVisible
                ? dismissalOffset
                : -(proxy.size.height + ToastKit.currentStyle.topPadding)

            ZStack(alignment: .top) {
                if isModal {
                    ToastKit.currentStyle.modalOverlayColor
                        .opacity(isVisible && !isDismissing ? 1 : 0)
                        .ignoresSafeArea()
                }

                if isModal {
                    interactiveContent(presentationOffset: presentationOffset)
                        .padding(.top, ToastKit.currentStyle.topPadding)
                        .padding(.horizontal, ToastKit.currentStyle.contentHorizontalPadding)
                } else {
                    VStack(spacing: 0) {
                        HStack(spacing: 0) {
                            Spacer(minLength: 0)
                            interactiveContent(presentationOffset: presentationOffset)
                            Spacer(minLength: 0)
                        }
                        .padding(.top, ToastKit.currentStyle.topPadding)

                        Spacer()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
            }
            .environment(\.toastPresentationHeight, proxy.size.height)
        }
        .coordinateSpace(name: "ToastKitRoot")
        .onPreferenceChange(ToastInteractiveFramePreferenceKey.self) { frames in
            ToastKit.setInteractiveFrames(frames)
        }
        .onAppear {
            ToastKit.setHideAction { reason in
                dismiss(reason: reason)
            }

            triggerAppearanceHapticIfNeeded()

            DispatchQueue.main.async {
                withAnimation(.spring(response: ToastKit.currentStyle.animationDuration, dampingFraction: 0.82)) {
                    isVisible = true
                }
            }
        }
        .onDisappear {
            ToastKit.setHideAction(nil)
        }
        .animation(.interactiveSpring(response: 0.35, dampingFraction: 0.82), value: dragOffset)
    }

    private func triggerAppearanceHapticIfNeeded() {
        #if os(iOS)
            guard ToastKit.currentStyle.hapticFeedbackEnabled else { return }

            let feedbackGenerator = UIImpactFeedbackGenerator(style: .light)
            feedbackGenerator.prepare()
            feedbackGenerator.impactOccurred(intensity: 0.7)
        #endif
    }

    private func interactiveContent(presentationOffset: CGFloat) -> some View {
        ViewThatFits(in: .horizontal) {
            content
                .fixedSize(horizontal: true, vertical: true)

            content
                .fixedSize(horizontal: false, vertical: true)
        }
            .frame(maxWidth: ToastKit.currentStyle.maxWidth)
            .background {
                GeometryReader { proxy in
                    Color.clear.preference(
                        key: ToastInteractiveFramePreferenceKey.self,
                        value: [proxy.frame(in: .named("ToastKitRoot"))]
                    )
                }
            }
            .contentShape(Rectangle())
            .offset(y: presentationOffset + offsetY)
            .scaleEffect(scale)
            .opacity(toastOpacity)
            .blur(radius: blurRadius + dismissalBlurRadius)
            .highPriorityGesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { _ in
                        if !isDragging {
                            isDragging = true
                            ToastKit.pauseDismissalForInteraction()
                        }
                    }
                    .updating($dragOffset) { value, state, _ in
                        state = value.translation
                    }
                    .onEnded { value in
                        isDragging = false

                        if let reason = interactiveTransition.dismissReason(
                            translationY: value.translation.height,
                            predictedTranslationY: value.predictedEndTranslation.height
                        ) {
                            ToastKit.hide(reason: reason)
                        } else {
                            ToastKit.resumeDismissalAfterInteraction()
                        }
                    }
            )
    }

    private func dismiss(reason: ToastDismissReason) {
        let animation: Animation
        let offset: CGFloat
        let blurRadius: CGFloat
        let delay: Duration

        switch reason {
        case .dragDown:
            animation = .easeOut(duration: 0.22)
            offset = 160
            blurRadius = 12
            delay = .milliseconds(240)
        case .dragUp:
            animation = .easeOut(duration: 0.18)
            offset = -160
            blurRadius = 12
            delay = .milliseconds(200)
        case .timeout, .programmatic:
            animation = .easeIn(duration: 0.22)
            offset = -32
            blurRadius = 14
            delay = .milliseconds(240)
        }

        withAnimation(animation) {
            isDismissing = true
            dismissalOffset = offset
            dismissalBlurRadius = blurRadius
            dismissalOpacity = 0
        }

        Task { @MainActor in
            try? await Task.sleep(for: delay)
            ToastKit.finishHide()
        }
    }
}

public struct ToastInfo: Sendable {
    public var type = ToastType.success
    public var msg: String?
    public var sfSymbolName: String?

    public init(type: ToastType = .success, msg: String? = nil) {
        self.type = type
        self.msg = msg
        sfSymbolName = type.defaultSFSymbolName
    }

    public init(type: ToastType = .success, msg: String? = nil, sfSymbolName: String?) {
        self.type = type
        self.msg = msg
        self.sfSymbolName = sfSymbolName
    }
}

public enum ToastType: Sendable {
    case success
    case warning
    case error
    case loading(Color)

    var defaultSFSymbolName: String? {
        switch self {
        case .success:
            return "checkmark.circle.fill"
        case .warning:
            return "exclamationmark.triangle.fill"
        case .error:
            return "xmark.circle.fill"
        case .loading:
            return "progress.indicator"
        }
    }
}

extension ToastType {
    var isLoading: Bool {
        if case .loading = self {
            return true
        }

        return false
    }

    func isSameKind(as other: ToastType) -> Bool {
        switch (self, other) {
        case (.success, .success), (.warning, .warning), (.error, .error), (.loading, .loading):
            true
        default:
            false
        }
    }
}

func shouldAnimateNumericText(from previousToastInfo: ToastInfo, to toastInfo: ToastInfo) -> Bool {
    guard previousToastInfo.type.isSameKind(as: toastInfo.type),
          let previousValue = previousToastInfo.msg.flatMap({ toastNumericValue(in: $0) }),
          let value = toastInfo.msg.flatMap({ toastNumericValue(in: $0) })
    else {
        return false
    }

    return previousValue != value
}

func toastNumericValue(in message: String) -> Double? {
    for token in message.split(whereSeparator: { !"0123456789.-".contains($0) }) {
        let candidate = String(token)

        guard candidate != "-", candidate != ".", candidate != "-." else {
            continue
        }

        if let value = Double(candidate) {
            return value
        }
    }

    return nil
}

@MainActor
private final class ToastInfoStore: ObservableObject {
    @Published var toastInfo: ToastInfo
    @Published private(set) var outgoingToastInfo: ToastInfo?
    @Published private(set) var transitionID = 0
    @Published private(set) var animatesNumericText = false
    @Published private(set) var isIncomingToastTransitioning = false

    init(toastInfo: ToastInfo) {
        self.toastInfo = toastInfo
    }

    func update(to toastInfo: ToastInfo) {
        animatesNumericText = shouldAnimateNumericText(from: self.toastInfo, to: toastInfo)
        self.toastInfo = toastInfo
    }

    func transition(to toastInfo: ToastInfo) {
        animatesNumericText = false
        outgoingToastInfo = self.toastInfo
        isIncomingToastTransitioning = true
        self.toastInfo = toastInfo
        transitionID &+= 1
    }

    func finishIncomingToastTransition(for transitionID: Int) {
        guard self.transitionID == transitionID else {
            return
        }

        isIncomingToastTransitioning = false
    }

    func clearOutgoingToast(for transitionID: Int) {
        guard self.transitionID == transitionID else {
            return
        }

        outgoingToastInfo = nil
    }
}

private enum ToastPresentation {
    case toastInfo(isModal: Bool)
    case custom(isModal: Bool)

    var isModal: Bool {
        switch self {
        case let .toastInfo(isModal), let .custom(isModal):
            return isModal
        }
    }

    var isToastInfo: Bool {
        if case .toastInfo = self {
            return true
        }

        return false
    }
}

public struct ToastStyle: Sendable {
    public var successBackgroundColor: Color
    public var warningBackgroundColor: Color
    public var errorBackgroundColor: Color
    public var loadingBackgroundColor: Color

    public var successBorderColor: Color
    public var warningBorderColor: Color
    public var errorBorderColor: Color
    public var loadingBorderColor: Color

    public var foregroundColor: Color
    public var font: Font
    public var symbolFont: Font
    public var monospacedDigits: Bool
    public var horizontalPadding: CGFloat
    public var verticalPadding: CGFloat
    public var contentHorizontalPadding: CGFloat
    public var maxWidth: CGFloat
    public var topPadding: CGFloat
    public var cornerRadius: CGFloat
    public var borderWidth: CGFloat
    public var shadowColor: Color
    public var shadowRadius: CGFloat
    public var shadowX: CGFloat
    public var shadowY: CGFloat
    public var modalOverlayColor: Color
    public var animationDuration: Double
    public var hapticFeedbackEnabled: Bool

    public init(
        successBackgroundColor: Color = .green.opacity(0.12),
        warningBackgroundColor: Color = .orange.opacity(0.12),
        errorBackgroundColor: Color = .red.opacity(0.12),
        loadingBackgroundColor: Color = .blue.opacity(0.12),
        successBorderColor: Color = .green.opacity(0.6),
        warningBorderColor: Color = .orange.opacity(0.6),
        errorBorderColor: Color = .red.opacity(0.6),
        loadingBorderColor: Color = .blue.opacity(0.6),
        foregroundColor: Color = .primary,
        font: Font = .system(size: 16, weight: .medium),
        symbolFont: Font = .system(size: 22, weight: .semibold),
        monospacedDigits: Bool = true,
        horizontalPadding: CGFloat = 10,
        verticalPadding: CGFloat = 10,
        contentHorizontalPadding: CGFloat = 30,
        maxWidth: CGFloat = 450,
        topPadding: CGFloat = 8,
        cornerRadius: CGFloat = 999,
        borderWidth: CGFloat = 0.5,
        shadowColor: Color = .black.opacity(0.1),
        shadowRadius: CGFloat = 30,
        shadowX: CGFloat = 0,
        shadowY: CGFloat = 5,
        modalOverlayColor: Color = .black.opacity(0.18),
        animationDuration: Double = 0.3,
        hapticFeedbackEnabled: Bool = true
    ) {
        self.successBackgroundColor = successBackgroundColor
        self.warningBackgroundColor = warningBackgroundColor
        self.errorBackgroundColor = errorBackgroundColor
        self.loadingBackgroundColor = loadingBackgroundColor
        self.successBorderColor = successBorderColor
        self.warningBorderColor = warningBorderColor
        self.errorBorderColor = errorBorderColor
        self.loadingBorderColor = loadingBorderColor
        self.foregroundColor = foregroundColor
        self.font = font
        self.symbolFont = symbolFont
        self.monospacedDigits = monospacedDigits
        self.horizontalPadding = horizontalPadding
        self.verticalPadding = verticalPadding
        self.contentHorizontalPadding = contentHorizontalPadding
        self.maxWidth = maxWidth
        self.topPadding = topPadding
        self.cornerRadius = cornerRadius
        self.borderWidth = borderWidth
        self.shadowColor = shadowColor
        self.shadowRadius = shadowRadius
        self.shadowX = shadowX
        self.shadowY = shadowY
        self.modalOverlayColor = modalOverlayColor
        self.animationDuration = animationDuration
        self.hapticFeedbackEnabled = hapticFeedbackEnabled
    }

    public static let `default` = ToastStyle()

    func backgroundColor(for type: ToastType) -> Color {
        switch type {
        case .success:
            return successBackgroundColor
        case .warning:
            return warningBackgroundColor
        case .error:
            return errorBackgroundColor
        case .loading:
            return loadingBackgroundColor
        }
    }

    func borderColor(for type: ToastType) -> Color {
        switch type {
        case .success:
            return successBorderColor
        case .warning:
            return warningBorderColor
        case .error:
            return errorBorderColor
        case .loading:
            return loadingBorderColor
        }
    }

    func glassTintColor(for type: ToastType) -> Color {
        borderColor(for: type)
            .opacity(0.3)
    }
}

public struct CommonToast: View {
    public let toastInfo: ToastInfo
    public let style: ToastStyle
    let animatesNumericText: Bool
    @State private var symbolAnimationTrigger = false

    public init(toastInfo: ToastInfo, style: ToastStyle = .default, animatesNumericText: Bool = false) {
        self.toastInfo = toastInfo
        self.style = style
        self.animatesNumericText = animatesNumericText
    }

    private var symbolName: String? {
        if let sfSymbolName = toastInfo.sfSymbolName {
            return sfSymbolName.isEmpty ? nil : sfSymbolName
        }

        return toastInfo.type.defaultSFSymbolName
    }

    private var symbolColor: Color {
        if case let .loading(color) = toastInfo.type {
            return color
        }

        return style.borderColor(for: toastInfo.type)
    }

    public var body: some View {
        HStack(spacing: 10) {
            if let sfSymbolName = symbolName {
                Image(systemName: sfSymbolName)
                    .font(style.symbolFont)
                    .imageScale(.medium)
                    .symbolRenderingMode(.multicolor)
                    .foregroundStyle(symbolColor)
                    .modifier(
                        ToastSymbolEffectModifier(
                            type: toastInfo.type,
                            trigger: symbolAnimationTrigger
                        )
                    )
            }

            if let msg = toastInfo.msg {
                if style.monospacedDigits {
                    toastMessage(msg)
                        .monospacedDigit()
                } else {
                    toastMessage(msg)
                }
            }
        }
        .font(style.font)
        .foregroundStyle(style.foregroundColor)
        .padding(.horizontal, style.horizontalPadding)
        .padding(.vertical, style.verticalPadding)
        .frame(maxWidth: style.maxWidth)
        .modifier(ToastSurfaceModifier(style: style, type: toastInfo.type))
        .padding(.horizontal, style.contentHorizontalPadding)
        .onAppear {
            symbolAnimationTrigger.toggle()
        }
    }

    @ViewBuilder
    private func toastMessage(_ msg: String) -> some View {
        if #available(iOS 17.0, macOS 14.0, *), animatesNumericText, let numericValue = toastNumericValue(in: msg) {
            Text(msg)
                .lineSpacing(4)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.numericText(value: numericValue))
                .animation(.smooth(duration: 0.25), value: numericValue)
        } else {
            Text(msg)
                .lineSpacing(4)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

@MainActor
private struct LiveCommonToast: View {
    @ObservedObject var store: ToastInfoStore
    @Environment(\.toastPresentationHeight) private var presentationHeight
    let style: ToastStyle
    @State private var outgoingBlurRadius: CGFloat = 0
    @State private var outgoingOpacity = 1.0

    var body: some View {
        ZStack {
            if let outgoingToastInfo = store.outgoingToastInfo {
                CommonToast(toastInfo: outgoingToastInfo, style: style)
                    .blur(radius: outgoingBlurRadius)
                    .opacity(outgoingOpacity)
                    .zIndex(0)
            }

            CommonToast(
                toastInfo: store.toastInfo,
                style: style,
                animatesNumericText: store.animatesNumericText
            )
                .offset(y: store.isIncomingToastTransitioning ? -(presentationHeight + style.topPadding) : 0)
                .zIndex(1)
        }
        .onChange(of: store.transitionID) { transitionID in
            animateOutgoingToast(for: transitionID)
        }
    }

    private func animateOutgoingToast(for transitionID: Int) {
        outgoingBlurRadius = 0
        outgoingOpacity = 1

        DispatchQueue.main.async {
            guard store.transitionID == transitionID else {
                return
            }

            withAnimation(.easeOut(duration: 0.18)) {
                outgoingBlurRadius = 6
                outgoingOpacity = 0
            }

            withAnimation(.spring(response: style.animationDuration, dampingFraction: 0.82)) {
                store.finishIncomingToastTransition(for: transitionID)
            }
        }

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(200))
            store.clearOutgoingToast(for: transitionID)
        }
    }
}

private struct ToastSymbolEffectModifier: ViewModifier {
    let type: ToastType
    let trigger: Bool

    @State private var isLoadingRotating = false

    func body(content: Content) -> some View {
        if #available(iOS 17.0, macOS 14.0, *) {
            switch type {
            case .success:
                content.symbolEffect(.bounce, options: .nonRepeating, value: trigger)
            case .warning:
                content.symbolEffect(.bounce, value: trigger)
            case .error:
                if #available(iOS 18.0, macOS 15.0, *) {
                    content.symbolEffect(.wiggle, value: trigger)
                } else {
                    content.symbolEffect(.bounce, options: .repeat(2), value: trigger)
                }
            case .loading:
                if #available(iOS 18.0, macOS 15.0, *) {
                    content
                        .symbolEffect(.variableColor.iterative, options: .repeat(.continuous), isActive: true)
                } else {
                    content
                        .rotationEffect(.degrees(isLoadingRotating ? 360 : 0))
                        .animation(
                            .linear(duration: 1.0).repeatForever(autoreverses: false),
                            value: isLoadingRotating
                        )
                        .onAppear { isLoadingRotating = true }
                        .onDisappear { isLoadingRotating = false }
                }
            }
        } else {
            content
        }
    }
}

private struct ToastSurfaceModifier: ViewModifier {
    let style: ToastStyle
    let type: ToastType

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: style.cornerRadius, style: .continuous)

        #if compiler(>=6.4)
            if #available(iOS 26.0, macOS 26.0, *) {
                content
                    .glassEffect(.regular.tint(style.glassTintColor(for: type)), in: shape)
                    .overlay {
                        shape
                            .strokeBorder(style.borderColor(for: type).opacity(0.35), lineWidth: style.borderWidth)
                    }
                    .shadow(color: style.shadowColor.opacity(0.7), radius: style.shadowRadius, x: style.shadowX, y: style.shadowY)
            } else {
                fallbackSurface(content: content, shape: shape)
            }
        #else
            fallbackSurface(content: content, shape: shape)
        #endif
    }

    private func fallbackSurface(content: Content, shape: RoundedRectangle) -> some View {
        content
            .background(style.backgroundColor(for: type), in: shape)
            .overlay {
                shape
                    .strokeBorder(style.borderColor(for: type), lineWidth: style.borderWidth)
            }
            .compositingGroup()
            .shadow(color: style.shadowColor, radius: style.shadowRadius, x: style.shadowX, y: style.shadowY)
    }
}
