//
//  ToastViews.swift
//  ToastKit
//

import SwiftUI

#if os(iOS)
    import UIKit
#elseif os(macOS)
    import AppKit
#endif

struct ToastHostView<Content: View>: View {
    let presentationID: UInt64
    let options: ToastPresentationOptions
    let hasAutomaticDismissal: Bool
    let content: Content
    @State private var isVisible = false
    @State private var isDismissing = false
    @State private var dismissalOffset: CGFloat = 0
    @State private var dismissalBlurRadius: CGFloat = 0
    @State private var dismissalOpacity = 1.0
    @GestureState private var dragOffset: CGSize = .zero
    @State private var isDragging = false
    @State private var isPressing = false
    @State private var isHovering = false
    @Environment(\.accessibilityReduceMotion) private var accessibilityReduceMotion
    private let interactiveTransition = ToastInteractiveTransition()

    init(
        presentationID: UInt64,
        options: ToastPresentationOptions,
        hasAutomaticDismissal: Bool,
        @ViewBuilder content: () -> Content
    ) {
        self.presentationID = presentationID
        self.options = options
        self.hasAutomaticDismissal = hasAutomaticDismissal
        self.content = content()
    }

    private var isModal: Bool {
        options.isModal
    }

    private var placementAlignment: Alignment {
        options.placement == .top ? .top : .bottom
    }

    private var placementEdge: Edge.Set {
        options.placement == .top ? .top : .bottom
    }

    private var offsetY: CGFloat {
        dragOffset.height
    }

    private var motionPolicy: ToastMotionPolicy {
        ToastMotionPolicy(reduceMotion: accessibilityReduceMotion)
    }

    private var scale: CGFloat {
        motionPolicy.usesSpatialTransitions
            ? interactiveTransition.scale(for: offsetY)
            : 1
    }

    private var blurRadius: CGFloat {
        motionPolicy.usesSpatialTransitions
            ? interactiveTransition.blurRadius(for: offsetY)
            : 0
    }

    private var toastOpacity: Double {
        interactiveTransition.opacity(for: offsetY) * dismissalOpacity
    }

    private var pressScale: CGFloat {
        guard motionPolicy.usesSpatialTransitions, isPressing else {
            return 1
        }

        return 1.025
    }

    var body: some View {
        GeometryReader { proxy in
            let presentationOffset: CGFloat = if isVisible {
                dismissalOffset
            } else if motionPolicy.usesSpatialTransitions {
                options.placement.directionalOffset(
                    distance: proxy.size.height + options.placement.edgePadding(in: ToastKit.currentStyle)
                )
            } else {
                0
            }

            ZStack(alignment: placementAlignment) {
                if isModal {
                    ToastKit.currentStyle.modalOverlayColor
                        .opacity(isVisible && !isDismissing ? 1 : 0)
                        .ignoresSafeArea()
                }

                Group {
                    if isModal {
                        interactiveContent(presentationOffset: presentationOffset)
                            .padding(.horizontal, ToastKit.currentStyle.contentHorizontalPadding)
                    } else {
                        HStack(spacing: 0) {
                            Spacer(minLength: 0)
                            interactiveContent(presentationOffset: presentationOffset)
                            Spacer(minLength: 0)
                        }
                    }
                }
                .padding(placementEdge, options.placement.edgePadding(in: ToastKit.currentStyle))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: placementAlignment)
            }
            .environment(\.toastPresentationHeight, proxy.size.height)
            .environment(\.toastPlacement, options.placement)
            .environment(\.toastPresentationID, presentationID)
            .environment(\.toastInteraction, options.interaction)
            .environment(\.toastHasAutomaticDismissal, hasAutomaticDismissal)
        }
        .coordinateSpace(name: "ToastKitRoot")
        .onPreferenceChange(ToastInteractiveFramePreferenceKey.self) { frames in
            ToastKit.setInteractiveFrames(frames, for: presentationID)
        }
        .onAppear {
            ToastKit.setHideAction(
                { reason in
                    dismiss(reason: reason)
                },
                for: presentationID
            )

            triggerAppearanceHapticIfNeeded()

            DispatchQueue.main.async {
                let animation: Animation = motionPolicy.usesSpatialTransitions
                    ? .spring(response: ToastKit.currentStyle.animationDuration, dampingFraction: 0.82)
                    : .easeOut(duration: 0.12)

                withAnimation(animation) {
                    isVisible = true
                }
            }
        }
        .onDisappear {
            ToastKit.clearHideAction(for: presentationID)
        }
        .animation(
            motionPolicy.usesSpatialTransitions
                ? .interactiveSpring(response: 0.35, dampingFraction: 0.82)
                : nil,
            value: dragOffset
        )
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
            .scaleEffect(scale * pressScale)
            .opacity(isVisible || motionPolicy.usesSpatialTransitions ? toastOpacity : 0)
            .blur(radius: blurRadius + dismissalBlurRadius)
            .simultaneousGesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { _ in
                        if !isDragging {
                            isDragging = true
                            updateInteractionPauseState()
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
                            ToastKit.hide(presentationID: presentationID, reason: reason)
                        } else {
                            updateInteractionPauseState()
                        }
                    }
            )
            .onLongPressGesture(
                minimumDuration: 0.45,
                perform: {
                    guard options.interaction == .expandable else {
                        return
                    }

                    ToastKit.expandAndPin(presentationID: presentationID)
                },
                onPressingChanged: { pressing in
                    isPressing = pressing
                    updateInteractionPauseState()
                }
            )
            .onHover { hovering in
                isHovering = hovering
                updateInteractionPauseState()
            }
            .modifier(
                ToastHostAccessibilityActions(
                    presentationID: presentationID,
                    isExpandable: options.interaction == .expandable
                )
            )
    }

    private func updateInteractionPauseState() {
        if isDragging || isPressing || isHovering {
            ToastKit.pauseDismissalForInteraction(presentationID: presentationID)
        } else {
            ToastKit.resumeDismissalAfterInteraction(presentationID: presentationID)
        }
    }

    private func dismiss(reason: ToastDismissReason) {
        let animation: Animation
        let offset: CGFloat
        let blurRadius: CGFloat
        let delay: Duration

        if !motionPolicy.usesSpatialTransitions {
            animation = .easeOut(duration: 0.12)
            offset = 0
            blurRadius = 0
            delay = .milliseconds(130)
        } else {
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
                offset = options.placement.directionalOffset(distance: 32)
                blurRadius = 14
                delay = .milliseconds(240)
            }
        }

        withAnimation(animation) {
            isDismissing = true
            dismissalOffset = offset
            dismissalBlurRadius = blurRadius
            dismissalOpacity = 0
        }

        ToastKit.scheduleFinishHide(after: delay, presentationID: presentationID)
    }
}

private struct ToastHostAccessibilityActions: ViewModifier {
    let presentationID: UInt64
    let isExpandable: Bool

    func body(content: Content) -> some View {
        if isExpandable {
            content
                .accessibilityAction(named: Text("Show Details and Keep on Screen")) {
                    ToastKit.expandAndPin(presentationID: presentationID)
                }
                .accessibilityAction(named: Text("Dismiss")) {
                    ToastKit.hide(presentationID: presentationID, reason: .programmatic)
                }
        } else {
            content
                .accessibilityAction(named: Text("Dismiss")) {
                    ToastKit.hide(presentationID: presentationID, reason: .programmatic)
                }
        }
    }
}

private enum ToastControlFocus: Hashable {
    case action
    case expand
    case dismiss
}

private struct ToastControlHitTarget: ViewModifier {
    func body(content: Content) -> some View {
        #if os(iOS)
            content
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        #elseif os(macOS)
            content
                .frame(minWidth: 28, minHeight: 28)
                .contentShape(Rectangle())
        #endif
    }
}

public struct CommonToast: View {
    public let toastInfo: ToastInfo
    public let style: ToastStyle
    let animatesNumericText: Bool
    let isExpandable: Bool
    let isExpanded: Bool
    let actionHandler: (@MainActor (ToastAction) -> Void)?
    let expandHandler: (@MainActor () -> Void)?
    let dismissHandler: (@MainActor () -> Void)?
    let focusChangedHandler: (@MainActor (Bool) -> Void)?
    let showsDismissButton: Bool
    @State private var symbolAnimationTrigger = false
    @State private var performedActionID: UUID?
    @FocusState private var focusedControl: ToastControlFocus?
    @Environment(\.accessibilityReduceMotion) private var accessibilityReduceMotion

    public init(toastInfo: ToastInfo, style: ToastStyle = .default, animatesNumericText: Bool = false) {
        self.toastInfo = toastInfo
        self.style = style
        self.animatesNumericText = animatesNumericText
        isExpandable = false
        isExpanded = false
        actionHandler = nil
        expandHandler = nil
        dismissHandler = nil
        focusChangedHandler = nil
        showsDismissButton = false
    }

    init(
        toastInfo: ToastInfo,
        style: ToastStyle,
        animatesNumericText: Bool,
        isExpandable: Bool,
        isExpanded: Bool,
        showsDismissButton: Bool,
        actionHandler: @escaping @MainActor (ToastAction) -> Void,
        expandHandler: @escaping @MainActor () -> Void,
        dismissHandler: @escaping @MainActor () -> Void,
        focusChangedHandler: @escaping @MainActor (Bool) -> Void
    ) {
        self.toastInfo = toastInfo
        self.style = style
        self.animatesNumericText = animatesNumericText
        self.isExpandable = isExpandable
        self.isExpanded = isExpanded
        self.showsDismissButton = showsDismissButton
        self.actionHandler = actionHandler
        self.expandHandler = expandHandler
        self.dismissHandler = dismissHandler
        self.focusChangedHandler = focusChangedHandler
    }

    private var symbolColor: Color {
        if case let .loading(color) = toastInfo.type {
            return color
        }

        return style.borderColor(for: toastInfo.type)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: isExpanded ? 10 : 0) {
            HStack(spacing: 10) {
                if let sfSymbolName = toastInfo.resolvedSFSymbolName {
                    Image(systemName: sfSymbolName)
                        .font(style.symbolFont)
                        .imageScale(.medium)
                        .symbolRenderingMode(.multicolor)
                        .foregroundStyle(symbolColor)
                        .accessibilityHidden(true)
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

                if let action = toastInfo.action,
                   let title = action.resolvedTitle
                {
                    Button(title) {
                        guard performedActionID != action.id else {
                            return
                        }

                        performedActionID = action.id
                        if let actionHandler {
                            actionHandler(action)
                        } else {
                            action.perform()
                        }
                    }
                    .buttonStyle(.borderless)
                    .fontWeight(.semibold)
                    .disabled(performedActionID == action.id)
                    .focused($focusedControl, equals: .action)
                    .modifier(ToastControlHitTarget())
                }

                if isExpandable, !isExpanded, let expandHandler {
                    Button(action: expandHandler) {
                        Image(systemName: "ellipsis.circle")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Show Details and Keep on Screen")
                    .focused($focusedControl, equals: .expand)
                    .modifier(ToastControlHitTarget())
                }

                if showsDismissButton, let dismissHandler {
                    Button(action: dismissHandler) {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Dismiss")
                    .focused($focusedControl, equals: .dismiss)
                    .modifier(ToastControlHitTarget())
                }
            }

            if isExpanded,
               let detail = toastInfo.detail?.trimmingCharacters(in: .whitespacesAndNewlines),
               !detail.isEmpty
            {
                Divider()
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .font(style.font)
        .foregroundStyle(style.foregroundColor)
        .padding(.horizontal, style.horizontalPadding)
        .padding(.vertical, style.verticalPadding)
        .frame(maxWidth: style.maxWidth)
        .modifier(ToastSurfaceModifier(style: style, type: toastInfo.type))
        .padding(.horizontal, style.contentHorizontalPadding)
        .accessibilityElement(
            children: toastInfo.action?.resolvedTitle != nil || isExpandable || showsDismissButton
                ? .contain
                : .combine
        )
        .onAppear {
            symbolAnimationTrigger.toggle()
        }
        .onChange(of: focusedControl) { focusedControl in
            focusChangedHandler?(focusedControl != nil)
        }
    }

    @ViewBuilder
    private func toastMessage(_ msg: String) -> some View {
        if #available(iOS 17.0, macOS 14.0, *),
           !accessibilityReduceMotion,
           animatesNumericText,
           let numericValue = toastNumericValue(in: msg)
        {
            Text(msg)
                .lineSpacing(4)
                .multilineTextAlignment(.leading)
                .lineLimit(isExpandable && !isExpanded ? 2 : nil)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.numericText(value: numericValue))
                .animation(.smooth(duration: 0.25), value: numericValue)
        } else {
            Text(msg)
                .lineSpacing(4)
                .multilineTextAlignment(.leading)
                .lineLimit(isExpandable && !isExpanded ? 2 : nil)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

@MainActor
struct LiveCommonToast: View {
    @ObservedObject var store: ToastInfoStore
    @Environment(\.toastPresentationHeight) private var presentationHeight
    @Environment(\.accessibilityReduceMotion) private var accessibilityReduceMotion
    @Environment(\.toastPlacement) private var placement
    @Environment(\.toastPresentationID) private var presentationID
    @Environment(\.toastInteraction) private var interaction
    @Environment(\.toastHasAutomaticDismissal) private var hasAutomaticDismissal
    let style: ToastStyle
    @State private var outgoingBlurRadius: CGFloat = 0
    @State private var outgoingOpacity = 1.0
    @State private var transitionTask: Task<Void, Never>?
    @FocusState private var focusedExpansionControl: ToastControlFocus?

    private var motionPolicy: ToastMotionPolicy {
        ToastMotionPolicy(reduceMotion: accessibilityReduceMotion)
    }

    var body: some View {
        ZStack {
            if let outgoingToastInfo = store.outgoingToastInfo {
                CommonToast(toastInfo: outgoingToastInfo, style: style)
                    .blur(radius: outgoingBlurRadius)
                    .opacity(outgoingOpacity)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .zIndex(0)
            }

            VStack(spacing: 8) {
                CommonToast(
                    toastInfo: store.toastInfo,
                    style: style,
                    animatesNumericText: store.animatesNumericText,
                    isExpandable: interaction == .expandable,
                    isExpanded: store.expansionState.isExpanded,
                    showsDismissButton: !hasAutomaticDismissal,
                    actionHandler: { action in
                        ToastKit.perform(action, presentationID: presentationID)
                    },
                    expandHandler: {
                        ToastKit.expandAndPin(presentationID: presentationID)
                    },
                    dismissHandler: {
                        ToastKit.hide(presentationID: presentationID, reason: .programmatic)
                    },
                    focusChangedHandler: { isFocused in
                        ToastKit.setDismissalPausedForPrimaryKeyboardFocus(
                            isFocused,
                            presentationID: presentationID
                        )
                    }
                )

                if store.expansionState.isExpanded, hasAutomaticDismissal {
                    expansionControls
                }
            }
                .offset(
                    y: store.isIncomingToastTransitioning && motionPolicy.usesSpatialTransitions
                        ? placement.directionalOffset(
                            distance: presentationHeight + placement.edgePadding(in: style)
                        )
                        : 0
                )
                .opacity(
                    store.isIncomingToastTransitioning && !motionPolicy.usesSpatialTransitions
                        ? 0
                        : 1
                )
                .zIndex(1)
        }
        .onChange(of: store.transitionID) { transitionID in
            animateOutgoingToast(for: transitionID)
        }
        .onDisappear {
            transitionTask?.cancel()
            transitionTask = nil
        }
        .onChange(of: focusedExpansionControl) { focusedExpansionControl in
            ToastKit.setDismissalPausedForExpansionKeyboardFocus(
                focusedExpansionControl != nil,
                presentationID: presentationID
            )
        }
    }

    private var expansionControls: some View {
        HStack(spacing: 14) {
            Button {
                if store.expansionState.isPinned {
                    ToastKit.resumePinnedPresentation(presentationID: presentationID)
                } else {
                    ToastKit.expandAndPin(presentationID: presentationID)
                }
            } label: {
                Image(systemName: store.expansionState.isPinned ? "timer" : "pin.fill")
            }
            .accessibilityLabel(
                store.expansionState.isPinned ? "Resume Auto-Dismiss" : "Keep on Screen"
            )
            .focused($focusedExpansionControl, equals: .expand)
            .modifier(ToastControlHitTarget())

            Button {
                ToastKit.hide(presentationID: presentationID, reason: .programmatic)
            } label: {
                Image(systemName: "xmark")
            }
            .accessibilityLabel("Dismiss")
            .focused($focusedExpansionControl, equals: .dismiss)
            .modifier(ToastControlHitTarget())
        }
        .buttonStyle(.borderless)
        .font(.callout.weight(.semibold))
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: Capsule())
    }

    private func animateOutgoingToast(for transitionID: Int) {
        transitionTask?.cancel()
        outgoingBlurRadius = 0
        outgoingOpacity = 1

        transitionTask = Task { @MainActor in
            await Task.yield()

            guard !Task.isCancelled else {
                return
            }

            guard store.transitionID == transitionID else {
                return
            }

            let outgoingAnimation: Animation = motionPolicy.usesSpatialTransitions
                ? .easeOut(duration: 0.18)
                : .easeOut(duration: 0.12)
            let incomingAnimation: Animation = motionPolicy.usesSpatialTransitions
                ? .spring(response: style.animationDuration, dampingFraction: 0.82)
                : .easeOut(duration: 0.12)

            withAnimation(outgoingAnimation) {
                outgoingBlurRadius = motionPolicy.usesSpatialTransitions ? 6 : 0
                outgoingOpacity = 0
            }

            withAnimation(incomingAnimation) {
                store.finishIncomingToastTransition(for: transitionID)
            }

            do {
                try await Task.sleep(
                    for: motionPolicy.usesSpatialTransitions
                        ? .milliseconds(200)
                        : .milliseconds(130)
                )
                try Task.checkCancellation()
            } catch {
                return
            }

            store.clearOutgoingToast(for: transitionID)
            transitionTask = nil
        }
    }
}

private struct ToastSymbolEffectModifier: ViewModifier {
    let type: ToastType
    let trigger: Bool

    @State private var isLoadingRotating = false
    @Environment(\.accessibilityReduceMotion) private var accessibilityReduceMotion

    func body(content: Content) -> some View {
        if accessibilityReduceMotion {
            content
        } else if #available(iOS 17.0, macOS 14.0, *) {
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
    @Environment(\.accessibilityReduceTransparency) private var accessibilityReduceTransparency

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: style.cornerRadius, style: .continuous)

        #if compiler(>=6.4)
            if #available(iOS 26.0, macOS 26.0, *), !accessibilityReduceTransparency {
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
            .background {
                if accessibilityReduceTransparency {
                    shape.fill(opaqueBackgroundColor)
                }
                shape.fill(style.backgroundColor(for: type))
            }
            .overlay {
                shape
                    .strokeBorder(style.borderColor(for: type), lineWidth: style.borderWidth)
            }
            .compositingGroup()
            .shadow(color: style.shadowColor, radius: style.shadowRadius, x: style.shadowX, y: style.shadowY)
    }

    private var opaqueBackgroundColor: Color {
        #if os(iOS)
            Color(uiColor: .systemBackground)
        #elseif os(macOS)
            Color(nsColor: .windowBackgroundColor)
        #endif
    }
}
