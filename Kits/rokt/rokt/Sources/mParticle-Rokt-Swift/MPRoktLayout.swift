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

import CoreFoundation
import Foundation
import SwiftUI
import Rokt_Widget
import RoktContracts
import mParticle_Apple_SDK_ObjC
#if SWIFT_PACKAGE
import mParticle_Rokt
import mParticle_Rokt_Internal
#endif

private struct InFlightLayoutKey: Hashable {
    let workspaceEpoch: UInt64
    let attributeEpoch: UInt64
    let userID: Int64?
    let profilePrivacyAttributes: [String: String]
    let consentPrivacyAttributes: [String: String]
    let identifier: String
    let locationName: String
    let attributes: [String: String]

    init(
        state: MPRoktKitImplementation.LayoutStateSnapshot,
        identifier: String,
        locationName: String,
        attributes: [String: String]
    ) {
        workspaceEpoch = state.workspaceEpoch
        attributeEpoch = state.attributeEpoch
        userID = state.userID
        profilePrivacyAttributes = state.profilePrivacyAttributes
        consentPrivacyAttributes = state.consentPrivacyAttributes
        self.identifier = identifier
        self.locationName = locationName
        self.attributes = attributes
    }
}

private struct PendingLayoutKey: Hashable {
    let state: MPRoktKitImplementation.LayoutStateSnapshot
    let identifier: String
    let locationName: String
    let attributes: [String: String]
}

private final class MountedLayoutLease {
    private let onRelease: () -> Void

    init(onRelease: @escaping () -> Void) {
        self.onRelease = onRelease
    }

    deinit {
        onRelease()
    }
}

private struct PendingPreparedLayout {
    let token: UInt64
    let preparedAttributes: [String: String]
    let options: RoktPlacementOptions
    var activeLeases: Int
}

private enum PreparedLayoutStoreResult {
    case stored
    case staleAttributes
    case sessionEnded
}

@available(iOS 15, *)
public class MPRoktLayout {
    public var roktLayout: RoktLayout?

    private static let pendingLock = NSLock()
    private static let maxPendingPreparedLayouts = 32
    private static var nextPendingToken: UInt64 = 0
    private static var pendingPreparedLayouts: [PendingLayoutKey: PendingPreparedLayout] = [:]
    private static var inFlightRefreshCallbacks: [InFlightLayoutKey: [() -> Void]] = [:]
    private static var didRegisterSessionInvalidation = false

    static var makeRoktLayout: (
        Binding<Bool>,
        String,
        String,
        [String: String],
        RoktConfig?,
        RoktPlacementOptions?,
        ((RoktEvent) -> Void)?
    ) -> RoktLayout = { sdkTriggered, identifier, location, attributes, config, placementOptions, onEvent in
        RoktLayout(
            sdkTriggered: sdkTriggered,
            identifier: identifier,
            location: location,
            attributes: attributes,
            config: config,
            placementOptions: placementOptions,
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
        Self.ensureSessionInvalidationRegistered()
        let initialState = MPRoktKitImplementation.activeLayoutState()
        let lookupKey = PendingLayoutKey(
            state: initialState,
            identifier: identifier,
            locationName: locationName,
            attributes: attributes
        )
        if sdkTriggered.wrappedValue,
           let (pending, lease) = Self.claimPendingPreparedLayout(for: lookupKey) {
            let leasedTrigger = Binding<Bool>(
                get: {
                    _ = lease
                    return sdkTriggered.wrappedValue
                },
                set: { newValue, transaction in
                    _ = lease
                    sdkTriggered.transaction(transaction).wrappedValue = newValue
                }
            )
            roktLayout = Self.makeRoktLayout(
                leasedTrigger,
                identifier,
                locationName,
                pending.preparedAttributes,
                config,
                pending.options,
                onEvent
            )
            return
        }

        let inFlightKey = InFlightLayoutKey(
            state: initialState,
            identifier: identifier,
            locationName: locationName,
            attributes: attributes
        )
        let joinedInFlight: Bool
        if sdkTriggered.wrappedValue {
            joinedInFlight = !Self.beginOrJoinInFlightPreparation(for: inFlightKey) {
                guard sdkTriggered.wrappedValue else { return }
                sdkTriggered.wrappedValue = false
                sdkTriggered.wrappedValue = true
            }
        } else {
            joinedInFlight = false
        }
        if joinedInFlight {
            return
        }

        // Capture the timestamp when the SwiftUI component is rendered
        let options = RoktPlacementOptions(timestamp: Int64(Date().timeIntervalSince1970 * 1000))
        let initializationLock = NSLock()
        var initializationFinished = false
        defer {
            initializationLock.lock()
            initializationFinished = true
            initializationLock.unlock()
        }

        MPRoktLayout
            .mpLog(
                "Initializing MPRoktLayout with arguments " +
                    "sdkTriggered:\(sdkTriggered.wrappedValue), " +
                    "viewName:\(identifier), " +
                    "locationName:\(locationName), " +
                    "attributes:\(attributes)"
            )

        MPRoktKitImplementation.prepareAttributesForLayout(attributes) { preparedAttributes, _ in
            let waitingRefreshes = Self.finishInFlightPreparation(for: inFlightKey)
            let completionState = MPRoktKitImplementation.activeLayoutState()
            let sessionCurrent = completionState.workspaceEpoch == initialState.workspaceEpoch
                && completionState.userID == initialState.userID
            let attributesCurrent = completionState.matchesInFlightEpoch(initialState)

            // An inline completion already has a layout for the first render. Refreshing it
            // would rebuild this view while the identify request is still pending.
            initializationLock.lock()
            let needsRefresh = initializationFinished
            if !needsRefresh && sessionCurrent {
                self.roktLayout = Self.makeRoktLayout(
                    sdkTriggered,
                    identifier,
                    locationName,
                    preparedAttributes,
                    config,
                    options,
                    onEvent
                )
            }
            initializationLock.unlock()

            if (!needsRefresh && sessionCurrent) || attributesCurrent {
                // Log custom event for selectPlacements call
                MPRoktKitImplementation.logSelectPlacementEvent(preparedAttributes)

                MPRoktLayout
                    .mpLog(
                        "Initializing RoktLayout with arguments " +
                            "sdkTriggered:\(sdkTriggered.wrappedValue), " +
                            "viewName: \(identifier), " +
                            "locationName:\(locationName), " +
                            "attributes:\(preparedAttributes)"
                    )

                if needsRefresh {
                    self.roktLayout = Self.makeRoktLayout(
                        sdkTriggered,
                        identifier,
                        locationName,
                        preparedAttributes,
                        config,
                        options,
                        onEvent
                    )
                }
            }

            guard needsRefresh && sessionCurrent && (sdkTriggered.wrappedValue || !waitingRefreshes.isEmpty) else {
                return
            }
            let completionKey = PendingLayoutKey(
                state: completionState,
                identifier: identifier,
                locationName: locationName,
                attributes: attributes
            )
            MPRoktLayout.mpLog("Triggering Rokt Swift UI re-render")
            DispatchQueue.main.async {
                let storeResult = Self.storePendingPreparedLayout(
                    preparedAttributes: preparedAttributes,
                    options: options,
                    for: completionKey,
                    initialState: initialState,
                    attributesCurrent: attributesCurrent
                )
                // End the old request if the workspace, session, or user account changed before refresh.
                guard storeResult != .sessionEnded else { return }
                if sdkTriggered.wrappedValue {
                    sdkTriggered.wrappedValue = false
                    sdkTriggered.wrappedValue = true
                }
                for refresh in waitingRefreshes {
                    refresh()
                }
            }
        }
    }

    private static func ensureSessionInvalidationRegistered() {
        let shouldRegister: Bool
        pendingLock.lock()
        if !didRegisterSessionInvalidation {
            didRegisterSessionInvalidation = true
            shouldRegister = true
        } else {
            shouldRegister = false
        }
        pendingLock.unlock()

        if shouldRegister {
            MPRoktKitImplementation.setLayoutSessionInvalidationHandler {
                Self.purgeStalePreparedLayouts()
            }
        }
    }

    private static func beginOrJoinInFlightPreparation(
        for key: InFlightLayoutKey,
        refresh: @escaping () -> Void
    ) -> Bool {
        let current = MPRoktKitImplementation.activeLayoutState()
        pendingLock.lock()
        defer { pendingLock.unlock() }
        inFlightRefreshCallbacks = inFlightRefreshCallbacks.filter {
            $0.key.workspaceEpoch == current.workspaceEpoch && $0.key.userID == current.userID
        }
        if var existing = inFlightRefreshCallbacks[key] {
            existing.append(refresh)
            inFlightRefreshCallbacks[key] = existing
            return false
        }
        inFlightRefreshCallbacks[key] = []
        return true
    }

    private static func finishInFlightPreparation(for key: InFlightLayoutKey) -> [() -> Void] {
        pendingLock.lock()
        defer { pendingLock.unlock() }
        return inFlightRefreshCallbacks.removeValue(forKey: key) ?? []
    }

    private static func storePendingPreparedLayout(
        preparedAttributes: [String: String],
        options: RoktPlacementOptions,
        for key: PendingLayoutKey,
        initialState: MPRoktKitImplementation.LayoutStateSnapshot,
        attributesCurrent: Bool
    ) -> PreparedLayoutStoreResult {
        let current = MPRoktKitImplementation.activeLayoutState()
        let storedToken: UInt64?
        pendingLock.lock()
        pendingPreparedLayouts = pendingPreparedLayouts.filter { $0.key.state == current }
        if initialState.workspaceEpoch != current.workspaceEpoch || initialState.userID != current.userID {
            pendingLock.unlock()
            return .sessionEnded
        }
        if !attributesCurrent || key.state != current {
            pendingLock.unlock()
            return .staleAttributes
        }
        nextPendingToken &+= 1
        let token = nextPendingToken
        pendingPreparedLayouts[key] = PendingPreparedLayout(
            token: token,
            preparedAttributes: preparedAttributes,
            options: options,
            activeLeases: 0
        )
        if pendingPreparedLayouts.count > maxPendingPreparedLayouts,
           let oldestKey = pendingPreparedLayouts.min(by: { $0.value.token < $1.value.token })?.key {
            pendingPreparedLayouts.removeValue(forKey: oldestKey)
        }
        storedToken = token
        pendingLock.unlock()
        if let storedToken {
            scheduleUnclaimedExpiry(for: key, token: storedToken)
        }
        return .stored
    }

    private static func scheduleUnclaimedExpiry(for key: PendingLayoutKey, token: UInt64) {
        let observer = CFRunLoopObserverCreateWithHandler(
            kCFAllocatorDefault,
            CFRunLoopActivity.beforeWaiting.rawValue,
            false,
            CFIndex.max
        ) { _, _ in
            Self.expireUnclaimedPreparedLayout(for: key, token: token)
        }
        if let observer {
            CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        }
    }

    private static func expireUnclaimedPreparedLayout(for key: PendingLayoutKey, token: UInt64) {
        pendingLock.lock()
        defer { pendingLock.unlock() }
        guard let entry = pendingPreparedLayouts[key],
              entry.token == token,
              entry.activeLeases == 0 else {
            return
        }
        pendingPreparedLayouts.removeValue(forKey: key)
    }

    private static func claimPendingPreparedLayout(
        for key: PendingLayoutKey
    ) -> (PendingPreparedLayout, MountedLayoutLease)? {
        let current = MPRoktKitImplementation.activeLayoutState()
        pendingLock.lock()
        defer { pendingLock.unlock() }
        pendingPreparedLayouts = pendingPreparedLayouts.filter { $0.key.state == current }
        guard key.state == current,
              var entry = pendingPreparedLayouts[key] else {
            return nil
        }
        entry.activeLeases += 1
        pendingPreparedLayouts[key] = entry
        let token = entry.token
        let lease = MountedLayoutLease {
            Self.releasePreparedLayoutLease(for: key, token: token)
        }
        return (entry, lease)
    }

    private static func releasePreparedLayoutLease(for key: PendingLayoutKey, token: UInt64) {
        pendingLock.lock()
        defer { pendingLock.unlock() }
        guard var entry = pendingPreparedLayouts[key],
              entry.token == token else {
            return
        }
        entry.activeLeases = max(0, entry.activeLeases - 1)
        if entry.activeLeases == 0 {
            pendingPreparedLayouts.removeValue(forKey: key)
        } else {
            pendingPreparedLayouts[key] = entry
        }
    }

    private static func purgeStalePreparedLayouts() {
        let current = MPRoktKitImplementation.activeLayoutState()
        pendingLock.lock()
        defer { pendingLock.unlock() }
        pendingPreparedLayouts = pendingPreparedLayouts.filter { $0.key.state == current }
        inFlightRefreshCallbacks = inFlightRefreshCallbacks.filter {
            $0.key.workspaceEpoch == current.workspaceEpoch && $0.key.userID == current.userID
        }
    }

    static func mpLog(_ message: String) {
        let msg = "MPRokt -> \(message)"
        if MParticle.sharedInstance().environment == .development {
            NSLog("%@", msg)
        }
    }
}
