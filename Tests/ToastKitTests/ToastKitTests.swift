import Testing
@testable import ToastKit

@Test func toastInfoInitializerStoresValues() {
    let toastInfo = ToastInfo(
        type: .warning,
        msg: "Network unstable",
        sfSymbolName: "exclamationmark.triangle.fill"
    )

    if case .warning = toastInfo.type {
        #expect(Bool(true))
    } else {
        #expect(Bool(false))
    }

    #expect(toastInfo.msg == "Network unstable")
    #expect(toastInfo.sfSymbolName == "exclamationmark.triangle.fill")
}

@Test func toastInfoSymbolOverrideDefaultsToNil() {
    let toastInfo = ToastInfo(type: .success, msg: "Saved")

    #expect(toastInfo.sfSymbolName == "checkmark.circle.fill")
}

@Test func toastInfoExplicitNilSymbolHidesIcon() {
    let toastInfo = ToastInfo(type: .success, msg: "Saved", sfSymbolName: nil)

    #expect(toastInfo.sfSymbolName == nil)
    #expect(toastInfo.resolvedSFSymbolName == nil)
}

@Test func toastInfoResolvesDefaultCustomAndEmptySymbols() {
    #expect(
        ToastInfo(type: .warning, msg: "Careful").resolvedSFSymbolName
            == "exclamationmark.triangle.fill"
    )
    #expect(
        ToastInfo(type: .success, msg: "Saved", sfSymbolName: "star.fill").resolvedSFSymbolName
            == "star.fill"
    )
    #expect(
        ToastInfo(type: .success, msg: "Saved", sfSymbolName: "").resolvedSFSymbolName
            == nil
    )
}

@Test func toastTypesProvideDefaultSymbols() {
    #expect(ToastType.success.defaultSFSymbolName == "checkmark.circle.fill")
    #expect(ToastType.warning.defaultSFSymbolName == "exclamationmark.triangle.fill")
    #expect(ToastType.error.defaultSFSymbolName == "xmark.circle.fill")
    #expect(ToastType.loading(.blue).defaultSFSymbolName == "progress.indicator")
}

@Test func toastTypesReportLoadingState() {
    #expect(ToastType.loading(.blue).isLoading)
    #expect(!ToastType.success.isLoading)
    #expect(!ToastType.warning.isLoading)
    #expect(!ToastType.error.isLoading)
}

@Test func toastTypesDistinguishKindsForTransitions() {
    #expect(ToastType.success.isSameKind(as: .success))
    #expect(ToastType.loading(.blue).isSameKind(as: .loading(.red)))
    #expect(!ToastType.success.isSameKind(as: .warning))
    #expect(!ToastType.loading(.blue).isSameKind(as: .success))
}

@Test func numericTextAnimationRequiresSameToastKindAndChangingNumber() {
    #expect(shouldAnimateNumericText(
        from: ToastInfo(type: .loading(.blue), msg: "Uploading 20%"),
        to: ToastInfo(type: .loading(.red), msg: "Uploading 45%")
    ))
    #expect(!shouldAnimateNumericText(
        from: ToastInfo(type: .success, msg: "Saved 20 files"),
        to: ToastInfo(type: .error, msg: "Saved 45 files")
    ))
    #expect(!shouldAnimateNumericText(
        from: ToastInfo(type: .warning, msg: "Network unstable"),
        to: ToastInfo(type: .warning, msg: "Network restored")
    ))
}

@Test func defaultToastStyleMatchesInitializerDefaults() {
    let defaultStyle = ToastStyle.default
    let initializedStyle = ToastStyle()

    #expect(defaultStyle.horizontalPadding == initializedStyle.horizontalPadding)
    #expect(defaultStyle.verticalPadding == initializedStyle.verticalPadding)
    #expect(defaultStyle.maxWidth == 450)
    #expect(defaultStyle.maxWidth == initializedStyle.maxWidth)
    #expect(defaultStyle.topPadding == initializedStyle.topPadding)
    #expect(defaultStyle.cornerRadius == initializedStyle.cornerRadius)
    #expect(defaultStyle.animationDuration == initializedStyle.animationDuration)
    #expect(defaultStyle.hapticFeedbackEnabled)
    #expect(defaultStyle.hapticFeedbackEnabled == initializedStyle.hapticFeedbackEnabled)
    #expect(defaultStyle.monospacedDigits == initializedStyle.monospacedDigits)
    #expect(String(describing: defaultStyle.symbolFont) == String(describing: initializedStyle.symbolFont))
}

@Test func toastStyleAllowsDisablingMonospacedDigits() {
    #expect(!ToastStyle(monospacedDigits: false).monospacedDigits)
}

@Test func toastStyleAllowsCustomMaximumWidth() {
    #expect(ToastStyle(maxWidth: 320).maxWidth == 320)
}

@Test func toastStyleAllowsDisablingHapticFeedback() {
    #expect(!ToastStyle(hapticFeedbackEnabled: false).hapticFeedbackEnabled)
}

@Test func dragTransitionDismissesUpwardAndDownwardGestures() {
    let transition = ToastInteractiveTransition()

    #expect(transition.dismissReason(translationY: -90, predictedTranslationY: -90) == .dragUp)
    #expect(transition.dismissReason(translationY: 90, predictedTranslationY: 90) == .dragDown)
    #expect(transition.dismissReason(translationY: 20, predictedTranslationY: 20) == nil)
}

@Test func unsafeToastDurationsNormalizeToSafeValues() {
    #expect(normalizedToastDuration(0) == 0)
    #expect(normalizedToastDuration(-1) == ToastDurationPolicy.defaultDuration)
    #expect(normalizedToastDuration(.nan) == ToastDurationPolicy.defaultDuration)
    #expect(normalizedToastDuration(.infinity) == ToastDurationPolicy.defaultDuration)
    #expect(normalizedToastDuration(.greatestFiniteMagnitude) == ToastDurationPolicy.maximumDuration)
    #expect(normalizedToastDuration(4.5) == 4.5)
}

@Test func staleDismissalCannotFinishANewerPresentation() {
    var lifecycle = ToastPresentationLifecycle()
    let firstPresentationID = lifecycle.beginPresentation()
    let didBeginFirstDismissal = lifecycle.beginDismissal(for: firstPresentationID)

    #expect(didBeginFirstDismissal)
    #expect(!lifecycle.canReuseActivePresentation)

    let secondPresentationID = lifecycle.beginPresentation()
    let didFinishStaleDismissal = lifecycle.finishDismissal(for: firstPresentationID)

    #expect(secondPresentationID != firstPresentationID)
    #expect(!didFinishStaleDismissal)
    #expect(lifecycle.activePresentationID == secondPresentationID)
    #expect(lifecycle.canReuseActivePresentation)
}

@Test func repeatedDismissalIsIdempotent() {
    var lifecycle = ToastPresentationLifecycle()
    let presentationID = lifecycle.beginPresentation()
    let didBeginDismissal = lifecycle.beginDismissal(for: presentationID)
    let didBeginRepeatedDismissal = lifecycle.beginDismissal(for: presentationID)
    let didFinishDismissal = lifecycle.finishDismissal(for: presentationID)
    let didFinishRepeatedDismissal = lifecycle.finishDismissal(for: presentationID)

    #expect(didBeginDismissal)
    #expect(!didBeginRepeatedDismissal)
    #expect(didFinishDismissal)
    #expect(!didFinishRepeatedDismissal)
    #expect(lifecycle.activePresentationID == nil)
}

@Test func interactionPausePreservesRemainingDismissalTime() {
    var timing = ToastDismissalTiming()

    #expect(timing.schedule(after: 3, now: 10) == 3)
    timing.pause(now: 12)
    #expect(timing.resume(now: 17) == 1)
}

@Test func durationUpdateWhilePausedRestartsOnlyAfterInteraction() {
    var timing = ToastDismissalTiming()

    #expect(timing.schedule(after: 3, now: 10) == 3)
    timing.pause(now: 11)
    #expect(timing.schedule(after: 5, now: 12) == nil)
    #expect(timing.resume(now: 20) == 5)
}

@Test func reduceMotionDisablesSpatialAndContinuousEffects() {
    let standardMotion = ToastMotionPolicy(reduceMotion: false)
    let reducedMotion = ToastMotionPolicy(reduceMotion: true)

    #expect(standardMotion.usesSpatialTransitions)
    #expect(standardMotion.usesContinuousEffects)
    #expect(!reducedMotion.usesSpatialTransitions)
    #expect(!reducedMotion.usesContinuousEffects)
}

@Test func accessibilityAnnouncementsSkipEmptyAndRepeatedLoadingUpdates() {
    let loading20 = ToastInfo(type: .loading(.blue), msg: "Uploading 20%")
    let loading40 = ToastInfo(type: .loading(.blue), msg: "Uploading 40%")
    let success = ToastInfo(type: .success, msg: "Upload complete")

    #expect(ToastInfo(type: .success, msg: "  ").accessibilityAnnouncement == nil)
    #expect(success.accessibilityAnnouncement == "Upload complete")
    #expect(!shouldAnnounceToastUpdate(from: loading20, to: loading40))
    #expect(shouldAnnounceToastUpdate(from: loading40, to: success))
}

@Test func semanticLifetimeAdaptsToContentAndNormalizesExplicitDurations() {
    let automatic = ToastPresentationOptions()
    let success = ToastInfo(type: .success, msg: "Saved")
    let retry = ToastInfo(
        type: .error,
        msg: "Upload failed",
        action: ToastAction(title: "Retry") {}
    )
    let loading = ToastInfo(type: .loading(.blue), msg: "Uploading")

    #expect(automatic.resolvedDuration(for: success) == ToastDurationPolicy.defaultDuration)
    #expect(automatic.resolvedDuration(for: retry) == ToastDurationPolicy.actionDuration)
    #expect(automatic.resolvedDuration(for: loading) == 0)
    #expect(
        ToastPresentationOptions(lifetime: .seconds(.infinity)).resolvedDuration(for: success)
            == ToastDurationPolicy.defaultDuration
    )
    #expect(ToastPresentationOptions(lifetime: .untilDismissed).resolvedDuration(for: success) == 0)
}

@Test func placementControlsEntranceAndAutomaticDismissalDirection() {
    #expect(ToastPlacement.top.directionalOffset(distance: 40) == -40)
    #expect(ToastPlacement.bottom.directionalOffset(distance: 40) == 40)
    #expect(ToastPlacement.top.edgePadding(in: .default) == ToastStyle.default.topPadding)
    #expect(ToastPlacement.bottom.edgePadding(in: .default) == ToastStyle.default.bottomPadding)
}

@Test func toastActionNormalizesVisibleTitleAndHasStableIdentity() {
    let retry = ToastAction(title: "  Retry  ") {}
    let hidden = ToastAction(title: "   ") {}

    #expect(retry.resolvedTitle == "Retry")
    #expect(hidden.resolvedTitle == nil)
    #expect(retry.id == retry.id)
    #expect(retry.id != ToastAction(title: "Retry") {}.id)
}

@Test func expansionPinsUntilAutomaticDismissalIsExplicitlyResumed() {
    var state = ToastExpansionState()

    #expect(!state.isExpanded)
    #expect(!state.isPinned)

    state.expandAndPin()
    #expect(state.isExpanded)
    #expect(state.isPinned)
    #expect(state.keepsDismissalPaused)

    state.resumeAutomaticDismissal()
    #expect(state.isExpanded)
    #expect(!state.isPinned)
    #expect(!state.keepsDismissalPaused)
}

@Test func presentationReuseRequiresMatchingTimerLayoutAndInteractionSemantics() {
    let success = ToastInfo(type: .success, msg: "Saved")
    let top = ToastPresentationOptions(
        placement: .top,
        lifetime: .seconds(2),
        interaction: .standard
    )
    let topLonger = ToastPresentationOptions(
        placement: .top,
        lifetime: .seconds(10),
        interaction: .standard
    )
    let bottom = ToastPresentationOptions(placement: .bottom)
    let expandable = ToastPresentationOptions(interaction: .expandable)
    let persistent = ToastPresentationOptions(lifetime: .untilDismissed)

    #expect(
        top.canReuseHost(
            for: topLonger,
            currentToastInfo: success,
            nextToastInfo: success
        )
    )
    #expect(
        !top.canReuseHost(
            for: bottom,
            currentToastInfo: success,
            nextToastInfo: success
        )
    )
    #expect(
        !top.canReuseHost(
            for: expandable,
            currentToastInfo: success,
            nextToastInfo: success
        )
    )
    #expect(
        !top.canReuseHost(
            for: persistent,
            currentToastInfo: success,
            nextToastInfo: success
        )
    )
}

@Test func pinAndPointerPauseMustBothClearBeforeTimerResumes() {
    var pauseState = ToastDismissalPauseState()

    let didStartPause = pauseState.pause(for: .interaction)
    let didStartSecondPause = pauseState.pause(for: .pinned)
    let didClearAllAfterUnpin = pauseState.resume(for: .pinned)
    #expect(didStartPause)
    #expect(!didStartSecondPause)
    #expect(!didClearAllAfterUnpin)
    #expect(pauseState.isPaused)
    let didClearAllAfterInteraction = pauseState.resume(for: .interaction)
    #expect(didClearAllAfterInteraction)
    #expect(!pauseState.isPaused)
    let didResumeAlreadyClearedReason = pauseState.resume(for: .interaction)
    #expect(!didResumeAlreadyClearedReason)
}

@Test func movingFocusBetweenControlGroupsKeepsDismissalPaused() {
    var pauseState = ToastDismissalPauseState()

    let didStartPrimaryPause = pauseState.pause(for: .primaryKeyboardFocus)
    let didStartExpansionPause = pauseState.pause(for: .expansionKeyboardFocus)
    let didClearAllAfterPrimaryBlur = pauseState.resume(for: .primaryKeyboardFocus)
    #expect(didStartPrimaryPause)
    #expect(!didStartExpansionPause)
    #expect(!didClearAllAfterPrimaryBlur)
    #expect(pauseState.isPaused)
    let didClearAllAfterExpansionBlur = pauseState.resume(for: .expansionKeyboardFocus)
    #expect(didClearAllAfterExpansionBlur)
    #expect(!pauseState.isPaused)
}
