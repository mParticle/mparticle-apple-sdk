//
//  MPRoktLayout.swift
//  mParticle-Rokt
//
//  Copyright 2025 Rokt Pte Ltd
//
//  Licensed under the Rokt Software Development Kit (SDK) Terms of Use
//  Version 2.0 (the "License");
//
//  You may not use this file except in compliance with the License.
//
//  You may obtain a copy of the License at https://rokt.com/sdk-license-2-0/

import Foundation
import SwiftUI
import Rokt_Widget
import RoktContracts
import mParticle_Apple_SDK_ObjC
#if SWIFT_PACKAGE
import mParticle_Rokt
import mParticle_Rokt_Internal
#endif

private final class DeferredCompletionBox {
    private let lock = NSLock()
    private var completion: (([String: String]?) -> Void)?

    init(_ completion: @escaping ([String: String]?) -> Void) {
        self.completion = completion
    }

    func complete(_ attributes: [String: String]?) {
        lock.lock()
        let handler = completion
        completion = nil
        lock.unlock()
        guard let handler else { return }
        if Thread.isMainThread {
            handler(attributes)
        } else {
            DispatchQueue.main.async {
                handler(attributes)
            }
        }
    }
}

private struct ActiveDeferredPreparation {
    let workspaceEpoch: UInt64
    let completionBox: DeferredCompletionBox
}

private enum ResolvedLayoutScreenViewId {
    case unresolved
    case resolved(String?, preparedFor: Int64?)
}

/// Tracks which user a retained layout's caller attributes belong to.
///
/// With no user at init (for example before the kit is active), the first accepted preparation binds
/// to the user it ran for. Ownership then moves only on an allowed change (this layout's own identify,
/// or the first sign-in after an anonymous mount) and becomes a known account as soon as the bound
/// user has a known identity, including a sign-in that keeps the same MPID. A later switch to a
/// different account cannot receive the attributes.
@available(iOS 15, *)
private final class LayoutUserOwnership {
    private let lock = NSLock()
    private var binding: MPRoktKitImplementation.LayoutUserBinding?

    init(_ binding: MPRoktKitImplementation.LayoutUserBinding?) {
        self.binding = binding
    }

    func claim(_ attributes: [String: String], currentUserID: Int64?) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if let binding,
           !MPRoktKitImplementation.layoutAttributes(
               attributes,
               mayPrepareFor: binding,
               currentUserID: currentUserID
           ) {
            return false
        }
        // Rebind only to the user that was just validated, never to one read after it changed.
        guard let currentUserID,
              let current = MPRoktKitImplementation.layoutUserBinding(),
              current.userID == currentUserID else {
            return true
        }
        if let binding, binding.userID == current.userID {
            if current.hadKnownIdentity, !binding.hadKnownIdentity {
                self.binding = current
            }
        } else {
            self.binding = current
        }
        return true
    }
}

/// Connects prepared attributes to the placement execution the SDK actually runs, so each accepted
/// execution logs one `selectPlacements` event with the attributes it was prepared with.
///
/// An accepted execution emits `ShowLoadingIndicator` and ends with `HideLoadingIndicator`, followed
/// by `PlacementFailure` when it fails. An execution rejected before it starts emits
/// `HideLoadingIndicator` and `PlacementFailure` without `ShowLoadingIndicator`. A request queued
/// while another is running emits nothing until it starts, and nothing at all if it is cancelled.
@available(iOS 15, *)
private final class PlacementAttempt {
    private let lock = NSLock()
    private let onEvent: ((RoktEvent) -> Void)?
    private var pendingAttributes: [String: String]?
    private var runActive = false
    private var suppressNextFailure = false

    init(onEvent: ((RoktEvent) -> Void)?) {
        self.onEvent = onEvent
    }

    func recordPreparedAttributes(_ attributes: [String: String]) {
        lock.lock()
        pendingAttributes = attributes
        suppressNextFailure = false
        lock.unlock()
    }

    func handle(_ event: RoktEvent) {
        var attributesToLog: [String: String]?
        lock.lock()
        if event is RoktEvent.ShowLoadingIndicator {
            // A run starts with the latest prepared attributes; a Show without new prepared
            // attributes (for example a payment step inside a displayed placement) is not a new run.
            if !runActive, let pending = pendingAttributes {
                attributesToLog = pending
                pendingAttributes = nil
                runActive = true
            }
            suppressNextFailure = false
        } else if event is RoktEvent.HideLoadingIndicator {
            // Ending a run: a failure that follows belongs to it and was logged at its start.
            suppressNextFailure = runActive
            runActive = false
        } else if event is RoktEvent.PlacementFailure {
            if suppressNextFailure {
                suppressNextFailure = false
            } else if !runActive, let pending = pendingAttributes {
                // Rejected before starting: still an attempt with these attributes.
                attributesToLog = pending
                pendingAttributes = nil
            }
        }
        lock.unlock()

        if let attributesToLog {
            if Thread.isMainThread {
                MPRoktKitImplementation.logSelectPlacementEvent(attributesToLog)
            } else {
                DispatchQueue.main.async {
                    MPRoktKitImplementation.logSelectPlacementEvent(attributesToLog)
                }
            }
        }
        onEvent?(event)
    }
}

@available(iOS 15, *)
public class MPRoktLayout {
    public var roktLayout: RoktLayout?

    private static let maxStaleAttributeRetries = 2
    private static let stateLock = NSLock()
    private static var nextPreparationID: UInt64 = 0
    private static var activePreparations: [UInt64: ActiveDeferredPreparation] = [:]
    private static var didRegisterWorkspaceStopHandler = false

    static var makeRoktLayout: (
        Binding<Bool>,
        String,
        String,
        AnyHashable?,
        @escaping (@escaping ([String: String]?) -> Void) -> Void,
        RoktConfig?,
        RoktPlacementOptions?,
        ((RoktEvent) -> Void)?
    ) -> RoktLayout = { sdkTriggered, identifier, location, token, prepare, config, options, onEvent in
        RoktLayout(
            sdkTriggered: sdkTriggered,
            identifier: identifier,
            location: location,
            deferredAttributes: RoktLayoutDeferredAttributes(
                invalidationToken: token,
                prepare
            ),
            config: config,
            placementOptions: options,
            onEvent: onEvent
        )
    }

    public init(
        sdkTriggered: Binding<Bool>,
        identifier: String,
        locationName: String = "",
        attributes: [String: String],
        config: RoktConfig? = nil,
        onEvent: ((RoktEvent) -> Void)? = nil
    ) {
        Self.ensureWorkspaceStopHandlerRegistered()
        let capturedUser = attributes.isEmpty
            ? nil
            : LayoutUserOwnership(MPRoktKitImplementation.layoutUserBinding())
        let invalidationToken = MPRoktKitImplementation.layoutInvalidationToken(for: attributes)
        let options = RoktPlacementOptions(timestamp: Int64(Date().timeIntervalSince1970 * 1000))
        let attempt = PlacementAttempt(onEvent: onEvent)

        MPRoktLayout
            .mpLog(
                "Initializing MPRoktLayout with arguments " +
                    "sdkTriggered:\(sdkTriggered.wrappedValue), " +
                    "viewName:\(identifier), " +
                    "locationName:\(locationName), " +
                    "attributes:\(attributes)"
            )

        let sdkTriggered = Binding(
            get: { sdkTriggered.wrappedValue && !MParticle.sharedInstance().optOut },
            set: { sdkTriggered.wrappedValue = $0 }
        )

        roktLayout = Self.makeRoktLayout(
            sdkTriggered,
            identifier,
            locationName,
            invalidationToken,
            { completion in
                let completionBox = DeferredCompletionBox(completion)
                guard sdkTriggered.wrappedValue else {
                    completionBox.complete(nil)
                    return
                }
                Self.prepareDeferredAttributes(
                    attributes,
                    identifier: identifier,
                    locationName: locationName,
                    sdkTriggered: sdkTriggered,
                    capturedUser: capturedUser,
                    remainingRetries: Self.maxStaleAttributeRetries,
                    attempt: attempt,
                    completionBox: completionBox
                )
            },
            config,
            options,
            { event in
                attempt.handle(event)
            }
        )
    }

    private static func prepareDeferredAttributes(
        _ attributes: [String: String],
        identifier: String,
        locationName: String,
        sdkTriggered: Binding<Bool>,
        capturedUser: LayoutUserOwnership?,
        resolvedScreenViewId: ResolvedLayoutScreenViewId = .unresolved,
        remainingRetries: Int,
        attempt: PlacementAttempt,
        completionBox: DeferredCompletionBox
    ) {
        let initialState = MPRoktKitImplementation.activeLayoutState()
        if let capturedUser, !capturedUser.claim(attributes, currentUserID: initialState.userID) {
            completionBox.complete(nil)
            return
        }
        let preparationID = registerActivePreparation(
            ActiveDeferredPreparation(
                workspaceEpoch: initialState.workspaceEpoch,
                completionBox: completionBox
            )
        )

        let onPrepared: ([String: String], Bool) -> Void = { preparedAttributes, _ in
            let finishOnMain = {
                guard removeActivePreparation(id: preparationID) != nil else {
                    completionBox.complete(nil)
                    return
                }
                let completionState = MPRoktKitImplementation.activeLayoutState()
                let sessionCurrent = completionState.workspaceEpoch == initialState.workspaceEpoch
                    && completionState.userID == initialState.userID
                guard sessionCurrent, sdkTriggered.wrappedValue else {
                    completionBox.complete(nil)
                    return
                }
                let attributesCurrent = completionState.matchesInFlightEpoch(initialState)
                if !attributesCurrent {
                    guard remainingRetries > 0 else {
                        completionBox.complete(nil)
                        return
                    }
                    Self.prepareDeferredAttributes(
                        attributes,
                        identifier: identifier,
                        locationName: locationName,
                        sdkTriggered: sdkTriggered,
                        capturedUser: capturedUser,
                        resolvedScreenViewId: resolvedScreenViewId,
                        remainingRetries: remainingRetries - 1,
                        attempt: attempt,
                        completionBox: completionBox
                    )
                    return
                }

                let deliverAttributes: ([String: String]) -> Void = { finalAttributes in
                    attempt.recordPreparedAttributes(finalAttributes)

                    MPRoktLayout
                        .mpLog(
                            "Initializing RoktLayout with arguments " +
                                "sdkTriggered:\(sdkTriggered.wrappedValue), " +
                                "viewName: \(identifier), " +
                                "locationName:\(locationName), " +
                                "attributes:\(finalAttributes)"
                        )

                    completionBox.complete(finalAttributes)
                }

                guard MPRoktKitImplementation.needsLayoutScreenViewIdWait(preparedAttributes) else {
                    deliverAttributes(preparedAttributes)
                    return
                }

                var completedSynchronously = true
                MPRoktKitImplementation.finishLayoutScreenViewId(preparedAttributes) { finishedAttributes in
                    let syncCompletion = Thread.isMainThread ? completedSynchronously : false
                    let finishDelivery = {
                        guard let finishedAttributes else {
                            completionBox.complete(nil)
                            return
                        }
                        let deliveryState = syncCompletion
                            ? completionState
                            : MPRoktKitImplementation.activeLayoutState()
                        guard deliveryState.workspaceEpoch == initialState.workspaceEpoch,
                              sdkTriggered.wrappedValue else {
                            completionBox.complete(nil)
                            return
                        }
                        // The user, consent, profile or attributes changed during the wait.
                        // Preparing again applies ownership rules and connection filters while
                        // keeping the original page lookup result so a retry never waits again or
                        // picks up another page.
                        if !deliveryState.matchesInFlightEpoch(initialState)
                            || deliveryState.filteredProfileAttributes != completionState.filteredProfileAttributes {
                            guard remainingRetries > 0 else {
                                completionBox.complete(nil)
                                return
                            }
                            let resolvedId = finishedAttributes["screen_view_id"]
                            Self.prepareDeferredAttributes(
                                attributes,
                                identifier: identifier,
                                locationName: locationName,
                                sdkTriggered: sdkTriggered,
                                capturedUser: capturedUser,
                                resolvedScreenViewId: .resolved(resolvedId, preparedFor: initialState.userID),
                                remainingRetries: remainingRetries - 1,
                                attempt: attempt,
                                completionBox: completionBox
                            )
                            return
                        }
                        deliverAttributes(finishedAttributes)
                    }
                    if Thread.isMainThread {
                        finishDelivery()
                    } else {
                        DispatchQueue.main.async(execute: finishDelivery)
                    }
                }
                completedSynchronously = false
            }
            if Thread.isMainThread {
                finishOnMain()
            } else {
                DispatchQueue.main.async(execute: finishOnMain)
            }
        }
        switch resolvedScreenViewId {
        case .unresolved:
            MPRoktKitImplementation.prepareAttributesForLayout(attributes, completion: onPrepared)
        case let .resolved(boundScreenViewId, preparedUserID):
            MPRoktKitImplementation.prepareAttributesForLayout(
                attributes,
                resolvedScreenViewId: boundScreenViewId,
                isSameUser: preparedUserID == initialState.userID,
                completion: onPrepared
            )
        }
    }

    private static func ensureWorkspaceStopHandlerRegistered() {
        let shouldRegister: Bool
        stateLock.lock()
        if !didRegisterWorkspaceStopHandler {
            didRegisterWorkspaceStopHandler = true
            shouldRegister = true
        } else {
            shouldRegister = false
        }
        stateLock.unlock()

        guard shouldRegister else { return }

        MPRoktKitImplementation.setLayoutWorkspaceStopHandler { stoppedEpochs in
            Self.handleWorkspaceStop(epochs: stoppedEpochs)
        }
    }

    private static func registerActivePreparation(_ preparation: ActiveDeferredPreparation) -> UInt64 {
        stateLock.lock()
        defer { stateLock.unlock() }
        nextPreparationID &+= 1
        let id = nextPreparationID
        activePreparations[id] = preparation
        return id
    }

    private static func removeActivePreparation(id: UInt64) -> ActiveDeferredPreparation? {
        stateLock.lock()
        defer { stateLock.unlock() }
        return activePreparations.removeValue(forKey: id)
    }

    private static func handleWorkspaceStop(epochs: ClosedRange<UInt64>) {
        let cancelled: [ActiveDeferredPreparation]
        stateLock.lock()
        var remaining: [UInt64: ActiveDeferredPreparation] = [:]
        var matched: [ActiveDeferredPreparation] = []
        for (id, preparation) in activePreparations {
            if epochs.contains(preparation.workspaceEpoch) {
                matched.append(preparation)
            } else {
                remaining[id] = preparation
            }
        }
        activePreparations = remaining
        cancelled = matched
        stateLock.unlock()
        for preparation in cancelled {
            preparation.completionBox.complete(nil)
        }
    }

    static func mpLog(_ message: String) {
        let msg = "MPRokt -> \(message)"
        if MParticle.sharedInstance().environment == .development {
            NSLog("%@", msg)
        }
    }
}
