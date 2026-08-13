//
//  ToastPolicies.swift
//  ToastKit
//

import SwiftUI

enum ToastDurationPolicy {
    static let defaultDuration: TimeInterval = 3
    static let actionDuration: TimeInterval = 8
    static let maximumDuration: TimeInterval = 24 * 60 * 60
}

func normalizedToastDuration(_ duration: TimeInterval) -> TimeInterval {
    guard duration.isFinite, duration >= 0 else {
        return ToastDurationPolicy.defaultDuration
    }

    return min(duration, ToastDurationPolicy.maximumDuration)
}

struct ToastMotionPolicy: Sendable {
    let reduceMotion: Bool

    var usesSpatialTransitions: Bool {
        !reduceMotion
    }

    var usesContinuousEffects: Bool {
        !reduceMotion
    }
}

extension ToastPlacement {
    func directionalOffset(distance: CGFloat) -> CGFloat {
        switch self {
        case .top:
            -abs(distance)
        case .bottom:
            abs(distance)
        }
    }

    func edgePadding(in style: ToastStyle) -> CGFloat {
        switch self {
        case .top:
            style.topPadding
        case .bottom:
            style.bottomPadding
        }
    }
}

extension ToastPresentationOptions {
    func resolvedDuration(for toastInfo: ToastInfo) -> TimeInterval {
        switch lifetime {
        case .automatic:
            if toastInfo.type.isLoading {
                return 0
            }

            return toastInfo.action?.resolvedTitle == nil
                ? ToastDurationPolicy.defaultDuration
                : ToastDurationPolicy.actionDuration
        case let .seconds(duration):
            return normalizedToastDuration(duration)
        case .untilDismissed:
            return 0
        }
    }

    func canReuseHost(
        for other: ToastPresentationOptions,
        currentToastInfo: ToastInfo,
        nextToastInfo: ToastInfo
    ) -> Bool {
        placement == other.placement
            && interaction == other.interaction
            && isModal == other.isModal
            && ((resolvedDuration(for: currentToastInfo) > 0)
                == (other.resolvedDuration(for: nextToastInfo) > 0))
    }
}

struct ToastExpansionState: Sendable, Equatable {
    private(set) var isExpanded = false
    private(set) var isPinned = false

    var keepsDismissalPaused: Bool {
        isPinned
    }

    mutating func expandAndPin() {
        isExpanded = true
        isPinned = true
    }

    mutating func resumeAutomaticDismissal() {
        isPinned = false
    }
}

struct ToastPresentationLifecycle: Sendable {
    private(set) var activePresentationID: UInt64?
    private(set) var isDismissing = false
    private var nextPresentationID: UInt64 = 0

    var canReuseActivePresentation: Bool {
        activePresentationID != nil && !isDismissing
    }

    mutating func beginPresentation() -> UInt64 {
        nextPresentationID &+= 1
        activePresentationID = nextPresentationID
        isDismissing = false
        return nextPresentationID
    }

    mutating func beginDismissal(for presentationID: UInt64) -> Bool {
        guard activePresentationID == presentationID, !isDismissing else {
            return false
        }

        isDismissing = true
        return true
    }

    mutating func finishDismissal(for presentationID: UInt64) -> Bool {
        guard activePresentationID == presentationID else {
            return false
        }

        activePresentationID = nil
        isDismissing = false
        return true
    }
}

struct ToastDismissalTiming: Sendable {
    private(set) var isPaused = false
    private var configuredDuration: TimeInterval = 0
    private var deadline: TimeInterval?
    private var remainingDuration: TimeInterval?

    mutating func schedule(after duration: TimeInterval, now: TimeInterval) -> TimeInterval? {
        configuredDuration = duration

        guard duration > 0 else {
            deadline = nil
            remainingDuration = nil
            return nil
        }

        guard !isPaused else {
            deadline = nil
            remainingDuration = duration
            return nil
        }

        deadline = now + duration
        remainingDuration = nil
        return duration
    }

    mutating func pause(now: TimeInterval) {
        guard !isPaused else {
            return
        }

        isPaused = true

        if let deadline {
            remainingDuration = max(deadline - now, 0)
        } else if configuredDuration > 0, remainingDuration == nil {
            remainingDuration = configuredDuration
        }

        deadline = nil
    }

    mutating func resume(now: TimeInterval) -> TimeInterval? {
        guard isPaused else {
            return nil
        }

        isPaused = false

        guard configuredDuration > 0 else {
            remainingDuration = nil
            deadline = nil
            return nil
        }

        let delay = max(remainingDuration ?? configuredDuration, 0)
        remainingDuration = nil
        deadline = now + delay
        return delay
    }

    mutating func reset() {
        isPaused = false
        configuredDuration = 0
        deadline = nil
        remainingDuration = nil
    }
}

enum ToastDismissalPauseReason: Sendable, Hashable {
    case interaction
    case primaryKeyboardFocus
    case expansionKeyboardFocus
    case pinned
}

struct ToastDismissalPauseState: Sendable {
    private var reasons: Set<ToastDismissalPauseReason> = []

    var isPaused: Bool {
        !reasons.isEmpty
    }

    mutating func pause(for reason: ToastDismissalPauseReason) -> Bool {
        let wasPaused = isPaused
        reasons.insert(reason)
        return !wasPaused
    }

    mutating func resume(for reason: ToastDismissalPauseReason) -> Bool {
        let didRemove = reasons.remove(reason) != nil
        return didRemove && !isPaused
    }

    mutating func reset() {
        reasons.removeAll(keepingCapacity: true)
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
