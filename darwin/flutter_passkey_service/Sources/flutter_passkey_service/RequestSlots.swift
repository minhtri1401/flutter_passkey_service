import Foundation

/// Pure state machine for in-flight passkey requests. There are two slots:
/// - modal: `register` / `authenticate`, which show a system sheet;
/// - background: conditional create now, autofill later; shows no sheet until the system decides.
///
/// Policies:
/// - modal while modal: reject (reported as `operationNotSupported`, as before);
/// - modal while background: cancel the background request, then proceed (decision D5);
/// - background while modal: reject;
/// - background while background: replace (matches Android). The caller force-completes the old
///   request with NOT_PERFORMED, cancels its controller, then starts the new one.
/// The caller frees a replaced/cancelled background slot itself (`finishBackground()`) rather than
/// waiting for the system's cancel callback, so the slot can never get stuck.
struct RequestSlots {
    enum Decision: Equatable {
        case proceed
        case cancelBackgroundThenProceed
        case reject
    }

    private(set) var modalActive = false
    private(set) var backgroundActive = false

    mutating func beginModal() -> Decision {
        if modalActive { return .reject }
        modalActive = true
        return backgroundActive ? .cancelBackgroundThenProceed : .proceed
    }

    mutating func beginBackground() -> Decision {
        if modalActive { return .reject }
        let replacing = backgroundActive
        backgroundActive = true
        return replacing ? .cancelBackgroundThenProceed : .proceed
    }

    mutating func finishModal() { modalActive = false }
    mutating func finishBackground() { backgroundActive = false }
}
