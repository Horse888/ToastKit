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
    private static var dismissalAnimationTask: Task<Void, Never>?
    private static var dismissalTiming = ToastDismissalTiming()
    private static var presentationLifecycle = ToastPresentationLifecycle()
    private static var hideAction: ((ToastDismissReason) -> Void)?
    private static var hideActionPresentationID: UInt64?
    private static var toastInfoStore: ToastInfoStore?
    private static var currentPresentation: ToastPresentation?
    private static var pendingInteractiveFrames: [CGRect]?
    private static var pendingInteractiveFramesPresentationID: UInt64?
    private static var isInteractiveFrameUpdateScheduled = false
    private static var dismissalPauseState = ToastDismissalPauseState()

    public static func configure(style: ToastStyle) {
        self.style = style
    }

    public static var currentStyle: ToastStyle {
        style
    }

    static func setHideAction(
        _ action: @escaping (ToastDismissReason) -> Void,
        for presentationID: UInt64
    ) {
        guard presentationLifecycle.activePresentationID == presentationID else {
            return
        }

        hideAction = action
        hideActionPresentationID = presentationID
    }

    static func clearHideAction(for presentationID: UInt64) {
        guard hideActionPresentationID == presentationID else {
            return
        }

        hideAction = nil
        hideActionPresentationID = nil
    }

    static func setInteractiveFrames(_ frames: [CGRect], for presentationID: UInt64) {
        guard presentationLifecycle.activePresentationID == presentationID else {
            return
        }

        guard pendingInteractiveFrames != frames, window?.interactiveFrames != frames else {
            return
        }

        pendingInteractiveFrames = frames
        pendingInteractiveFramesPresentationID = presentationID

        guard !isInteractiveFrameUpdateScheduled else {
            return
        }

        isInteractiveFrameUpdateScheduled = true
        DispatchQueue.main.async {
            isInteractiveFrameUpdateScheduled = false

            guard let pendingInteractiveFrames,
                  let pendingInteractiveFramesPresentationID
            else {
                return
            }

            self.pendingInteractiveFrames = nil
            self.pendingInteractiveFramesPresentationID = nil

            guard presentationLifecycle.activePresentationID == pendingInteractiveFramesPresentationID,
                  window?.interactiveFrames != pendingInteractiveFrames
            else {
                return
            }

            window?.interactiveFrames = pendingInteractiveFrames
        }
    }

    public static func show(_ toastInfo: ToastInfo, duration: TimeInterval = 3, isModal: Bool = false) {
        show(
            toastInfo,
            options: ToastPresentationOptions(
                lifetime: .seconds(duration),
                isModal: isModal
            )
        )
    }

    public static func show(_ toastInfo: ToastInfo, options: ToastPresentationOptions) {
        let duration = options.resolvedDuration(for: toastInfo)

        if canUpdatePresentedToast(with: toastInfo, options: options) {
            dismissTask?.cancel()
            dismissTask = nil
            let previousToastInfo = toastInfoStore?.toastInfo
            withAnimation(.easeInOut(duration: 0.2)) {
                toastInfoStore?.update(to: toastInfo)
            }
            if let previousToastInfo,
               shouldAnnounceToastUpdate(from: previousToastInfo, to: toastInfo)
            {
                announceAccessibility(toastInfo)
            }
            currentPresentation = .toastInfo(options: options)
            scheduleDismissal(after: duration)
            return
        }

        if canTransitionPresentedToast(with: toastInfo, options: options) {
            dismissTask?.cancel()
            dismissTask = nil
            let previousToastInfo = toastInfoStore?.toastInfo
            toastInfoStore?.transition(to: toastInfo)
            if let previousToastInfo,
               shouldAnnounceToastUpdate(from: previousToastInfo, to: toastInfo)
            {
                announceAccessibility(toastInfo)
            }
            currentPresentation = .toastInfo(options: options)
            scheduleDismissal(after: duration)
            return
        }

        let store = ToastInfoStore(toastInfo: toastInfo)
        toastInfoStore = store
        currentPresentation = .toastInfo(options: options)

        let didPresent = present(duration: duration, options: options) {
            LiveCommonToast(store: store, style: style)
        }

        if !didPresent {
            toastInfoStore = nil
            currentPresentation = nil
        } else {
            announceAccessibility(toastInfo)
        }
    }

    public static func showError(_ message: String, duration: TimeInterval = 3, isModal: Bool = false) {
        logger.error("An error toast was presented.")
        show(ToastInfo(type: .error, msg: message), duration: duration, isModal: isModal)
    }

    public static func show<Content: View>(
        duration: TimeInterval = 3,
        isModal: Bool = false,
        @ViewBuilder content: @escaping () -> Content
    ) {
        show(
            options: ToastPresentationOptions(
                lifetime: .seconds(duration),
                isModal: isModal
            ),
            content: content
        )
    }

    public static func show<Content: View>(
        options: ToastPresentationOptions,
        @ViewBuilder content: @escaping () -> Content
    ) {
        toastInfoStore = nil
        currentPresentation = .custom(options: options)
        let duration = options.resolvedDuration(for: ToastInfo())

        let didPresent = present(duration: duration, options: options, content: content)

        if !didPresent {
            currentPresentation = nil
        }
    }

    @discardableResult
    private static func present<Content: View>(
        duration: TimeInterval,
        options: ToastPresentationOptions,
        @ViewBuilder content: @escaping () -> Content
    ) -> Bool {
        let duration = normalizedToastDuration(duration)
        dismissTask?.cancel()
        dismissTask = nil
        let previousWindow = window

        guard let window = activeWindow() else {
            logger.error("Unable to present toast because no active presentation window is available.")
            if let presentationID = presentationLifecycle.activePresentationID {
                finishHide(presentationID: presentationID)
            }
            previousWindow?.hidePresentedContent()
            return false
        }

        dismissalAnimationTask?.cancel()
        dismissalAnimationTask = nil
        dismissalTiming.reset()
        hideAction = nil
        hideActionPresentationID = nil
        pendingInteractiveFrames = nil
        pendingInteractiveFramesPresentationID = nil
        dismissalPauseState.reset()

        let presentationID = presentationLifecycle.beginPresentation()
        let host = ToastHostView(
            presentationID: presentationID,
            options: options,
            hasAutomaticDismissal: duration > 0,
            content: content
        )
            .id(presentationID)
        guard window.present(host: host, isModal: options.isModal) else {
            _ = presentationLifecycle.finishDismissal(for: presentationID)
            return false
        }

        scheduleDismissal(after: duration)
        return true
    }

    public static func hide() {
        hide(reason: .programmatic)
    }

    public static func hide(reason: ToastDismissReason) {
        dismissTask?.cancel()
        dismissTask = nil
        dismissalTiming.reset()

        guard let presentationID = presentationLifecycle.activePresentationID,
              presentationLifecycle.beginDismissal(for: presentationID)
        else {
            return
        }

        if hideActionPresentationID == presentationID, let hideAction {
            hideAction(reason)
            return
        }

        finishHide(presentationID: presentationID)
    }

    static func scheduleFinishHide(after delay: Duration, presentationID: UInt64) {
        dismissalAnimationTask?.cancel()
        dismissalAnimationTask = Task { @MainActor in
            do {
                try await Task.sleep(for: delay)
                try Task.checkCancellation()
                finishHide(presentationID: presentationID)
            } catch {
                return
            }
        }
    }

    static func finishHide(presentationID: UInt64) {
        guard presentationLifecycle.finishDismissal(for: presentationID) else {
            return
        }

        dismissTask?.cancel()
        dismissTask = nil
        dismissalAnimationTask?.cancel()
        dismissalAnimationTask = nil
        hideAction = nil
        hideActionPresentationID = nil
        toastInfoStore = nil
        currentPresentation = nil
        pendingInteractiveFrames = nil
        pendingInteractiveFramesPresentationID = nil
        isInteractiveFrameUpdateScheduled = false
        dismissalPauseState.reset()
        dismissalTiming.reset()

        window?.hidePresentedContent()
    }

    static func presentationWindowDidBecomeUnavailable() {
        guard let presentationID = presentationLifecycle.activePresentationID else {
            window?.hidePresentedContent()
            return
        }

        finishHide(presentationID: presentationID)
    }

    static func pauseDismissalForInteraction(presentationID: UInt64) {
        guard presentationLifecycle.activePresentationID == presentationID,
              presentationLifecycle.canReuseActivePresentation
        else {
            return
        }

        pauseDismissal(for: .interaction)
    }

    static func resumeDismissalAfterInteraction(presentationID: UInt64) {
        guard presentationLifecycle.activePresentationID == presentationID,
              presentationLifecycle.canReuseActivePresentation
        else {
            return
        }

        resumeDismissal(for: .interaction)
    }

    static func setDismissalPausedForPrimaryKeyboardFocus(
        _ isPaused: Bool,
        presentationID: UInt64
    ) {
        setDismissalPaused(
            isPaused,
            for: .primaryKeyboardFocus,
            presentationID: presentationID
        )
    }

    static func setDismissalPausedForExpansionKeyboardFocus(
        _ isPaused: Bool,
        presentationID: UInt64
    ) {
        setDismissalPaused(
            isPaused,
            for: .expansionKeyboardFocus,
            presentationID: presentationID
        )
    }

    private static func setDismissalPaused(
        _ isPaused: Bool,
        for reason: ToastDismissalPauseReason,
        presentationID: UInt64
    ) {
        guard presentationLifecycle.activePresentationID == presentationID,
              presentationLifecycle.canReuseActivePresentation
        else {
            return
        }

        if isPaused {
            pauseDismissal(for: reason)
        } else {
            resumeDismissal(for: reason)
        }
    }

    private static func pauseDismissal(for reason: ToastDismissalPauseReason) {
        guard dismissalPauseState.pause(for: reason) else {
            return
        }

        dismissalTiming.pause(now: ProcessInfo.processInfo.systemUptime)
        dismissTask?.cancel()
        dismissTask = nil
    }

    private static func resumeDismissal(for reason: ToastDismissalPauseReason) {
        guard dismissalPauseState.resume(for: reason),
              let delay = dismissalTiming.resume(now: ProcessInfo.processInfo.systemUptime)
        else {
            return
        }

        startDismissalTask(after: delay)
    }

    static func expandAndPin(presentationID: UInt64) {
        guard presentationLifecycle.activePresentationID == presentationID,
              presentationLifecycle.canReuseActivePresentation,
              currentPresentation?.options.interaction == .expandable,
              let toastInfoStore
        else {
            return
        }

        toastInfoStore.expandAndPin()
        pauseDismissal(for: .pinned)
    }

    static func resumePinnedPresentation(presentationID: UInt64) {
        guard presentationLifecycle.activePresentationID == presentationID,
              presentationLifecycle.canReuseActivePresentation,
              toastInfoStore?.expansionState.isPinned == true
        else {
            return
        }

        toastInfoStore?.resumeAutomaticDismissal()
        resumeDismissal(for: .pinned)
    }

    static func hide(presentationID: UInt64, reason: ToastDismissReason) {
        guard presentationLifecycle.activePresentationID == presentationID else {
            return
        }

        hide(reason: reason)
    }

    static func perform(_ action: ToastAction, presentationID: UInt64) {
        guard presentationLifecycle.activePresentationID == presentationID,
              toastInfoStore?.toastInfo.action?.id == action.id
        else {
            return
        }

        if action.dismissAfterPerforming {
            hide(presentationID: presentationID, reason: .programmatic)
        }

        action.perform()
    }

    private static func scheduleDismissal(after duration: TimeInterval) {
        dismissTask?.cancel()
        dismissTask = nil

        guard let delay = dismissalTiming.schedule(
            after: normalizedToastDuration(duration),
            now: ProcessInfo.processInfo.systemUptime
        ) else {
            return
        }

        startDismissalTask(after: delay)
    }

    private static func startDismissalTask(after delay: TimeInterval) {
        guard delay > 0 else {
            hide(reason: .timeout)
            return
        }

        dismissTask = Task { @MainActor in
            do {
                try await Task.sleep(for: .seconds(delay))
                try Task.checkCancellation()
                hide(reason: .timeout)
            } catch {
                return
            }
        }
    }

    private static func announceAccessibility(_ toastInfo: ToastInfo) {
        guard let announcement = toastInfo.accessibilityAnnouncement else {
            return
        }

        #if os(iOS)
            UIAccessibility.post(notification: .announcement, argument: announcement)
        #elseif os(macOS)
            NSAccessibility.post(
                element: NSApplication.shared,
                notification: .announcementRequested,
                userInfo:
                [
                    .announcement: announcement,
                    .priority: NSAccessibilityPriorityLevel.medium.rawValue,
                ]
            )
        #endif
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
        guard let parentWindow = ToastWindow.bestAvailableParentWindow() else {
            logger.error("Unable to present toast because no active parent window is available.")
            return nil
        }

        if let window {
            window.attachIfNeeded(to: parentWindow)
            return window
        }

        let toastWindow = ToastWindow(parentWindow: parentWindow)
        window = toastWindow
        return toastWindow
        #endif
    }

    private static func canUpdatePresentedToast(
        with toastInfo: ToastInfo,
        options: ToastPresentationOptions
    ) -> Bool {
        guard presentationLifecycle.canReuseActivePresentation else {
            return false
        }

        guard let currentPresentation,
              currentPresentation.isToastInfo,
              let toastInfoStore,
              currentPresentation.options.canReuseHost(
                  for: options,
                  currentToastInfo: toastInfoStore.toastInfo,
                  nextToastInfo: toastInfo
              )
        else {
            return false
        }

        guard toastInfoStore.toastInfo.type.isSameKind(as: toastInfo.type) else {
            return false
        }

        return window?.hasPresentedContent == true
    }

    private static func canTransitionPresentedToast(
        with toastInfo: ToastInfo,
        options: ToastPresentationOptions
    ) -> Bool {
        guard presentationLifecycle.canReuseActivePresentation else {
            return false
        }

        guard let currentPresentation,
              currentPresentation.isToastInfo,
              let toastInfoStore,
              currentPresentation.options.canReuseHost(
                  for: options,
                  currentToastInfo: toastInfoStore.toastInfo,
                  nextToastInfo: toastInfo
              )
        else {
            return false
        }

        guard !toastInfoStore.toastInfo.type.isSameKind(as: toastInfo.type) else {
            return false
        }

        return window?.hasPresentedContent == true
    }
}
