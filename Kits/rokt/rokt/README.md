# mParticle Rokt Kit

[Rokt](https://www.rokt.com) integration kit for the [mParticle Apple SDK](https://github.com/mParticle/mparticle-apple-sdk).

## Installation

### Swift Package Manager

Add the package dependency to your `Package.swift` or via Xcode:

```swift
.package(
    url: "https://github.com/mparticle-integrations/mp-apple-integration-rokt",
    .upToNextMajor(from: "9.0.0")
)
```

Then add `mParticle-Rokt` as a dependency of your target.

### CocoaPods

Add the kit dependency to your app's Podfile:

```ruby
pod 'mParticle-Rokt', '~> 9.0'
```

## Verifying the Integration

After installing, rebuild and launch your app. With the mParticle log level set to Debug or higher, you should see the following in your Xcode console:

```bash
Included kits: { Rokt }
```

## Usage

### Placements

```swift
MParticle.sharedInstance().rokt.selectPlacements("checkout",
                                                  attributes: ["email": "user@example.com"],
                                                  embeddedViews: ["Location1": embeddedView],
                                                  config: nil) { event in
    if event is RoktEvent.PlacementReady {
        // Placement is ready
    }
}
```

### Cold-start behavior

During app startup, the mParticle kit initialization callback (`onKitsInitialized:`) can fire
before the Rokt SDK finishes its `/v2/init` request (it runs immediately if kits are already
initialized). With the companion iOS SDK cold-start change, calls to `selectPlacements` or
`selectShoppableAds` made while Rokt initialization is in flight wait up to 3 seconds (counted from
when the app makes the call, including mParticle queue time) and run once initialization succeeds.
Inside the Rokt SDK cold-start queue, if the active view controller is known at call time and
differs when initialization finishes, the held call is dropped with `PlacementFailure`; if the
screen is unknown at call time, the call is kept up to the 3-second limit. A second call while one
is held in the Rokt SDK cold-start queue is refused with `PlacementFailure` rather than showing two
offers. If initialization fails or times out, the call emits `PlacementFailure`. Calling
`clearSession()` cancels calls queued inside the Rokt SDK and appearance-deferred kit entries (not
messages already dispatched on the kit queue).

No new public API is added; cold-start diagnostic reasons stay internal under `[NOT_INITIALIZED]`.

If your app waits explicitly before requesting a placement, listen for the global
`RoktEvent.InitComplete` event with `success == true` rather than `onKitsInitialized:`.

### Placement analytics

Placement requests log `selectPlacements` or `selectShoppableAds` events with type
`Other`. These events contain no custom attributes, so Rokt-visible identities,
user attributes, and caller-supplied placement attributes are not copied into
analytics events forwarded to other kits. The attributes sent directly to Rokt
are unaffected. This also applies to `MPRoktLayout`.

The kit reads settings supplied at launch and through configuration updates.
Malformed dashboard attribute mappings are ignored, while valid mapping entries
continue to apply. Invalid hashed-email identity settings are treated as
unconfigured, allowing placement requests to continue.

### Payment and order attributes

Payment and order attributes describe a single placement call. Rokt receives
them only on the call that passes them with a non-empty value, never from a
stored copy, so a later call that omits one cannot send an earlier order's value.
Pass them on every call that needs them.

With core 9.6.0 or later the kit does not save them to the user profile. Older
cores save placement attributes themselves, and on those the kit also saves the
mapped names so connection filters still apply. The kit never removes copies
already on the profile, saved by earlier releases or set by the app. Other placement attributes, such as `firstname`, are still saved to the profile when
non-empty and sent with later calls. In `selectPlacements`, passing an empty string for an allowed non-per-call key
overrides any stored profile value for that call without overwriting the profile,
except for protected privacy and sandbox keys (`noFunctional`, `noTargeting`,
`doNotShareOrSell`, `gpcEnabled`, and `sandbox`) and email identity keys (`email`,
`emailsha256`), which empty values never override.

These keys are matched after lowercasing and removing every character other than
letters, digits and `.`, so `paymentType`, `payment_type` and `Payment-Type` all
match: `paymenttype`, `rawpaymenttype`, `paymentmethod`, `ccbin`, `rawccbin`,
`paymentbinfirst6`, `cardtype`, `last4`, `paypalpayerid`, `confirmationref`,
`confirmationnum`, `confirmationnumber`, `orderid`, `ordernumber`,
`transactionid`, `amount`, `totalprice`, `subtotal`, `tax`, `shipping`,
`discount`, `currency`, `cartitems`, `quantity`, `conversiontype`, and any key
starting with `paymentserviceprovider`. Names a dashboard mapping links to one of
these keys are per-call too: a renamed key (through any chain of renames) and a
caller name renamed to one of them.

### Shoppable Ads

Shoppable Ads enable in-placement purchases via Apple Pay (or another registered payment extension). Currently we support Stripe as a payment extension, however, if you need support for a different payment provider please reach out to your dedicated account team. The `stripePublishableKey` configured in the mParticle dashboard is automatically forwarded to Rokt — no manual key management needed in code.

**Step 1 — Register a payment extension once** (e.g., at app start):

```swift
MParticle.sharedInstance().rokt.registerPaymentExtension(stripeExtension)
```

```objective-c
[[MParticle sharedInstance].rokt registerPaymentExtension:stripeExtension];
```

**Step 2 — Display a Shoppable Ads placement:**

```swift
MParticle.sharedInstance().rokt.selectShoppableAds("ShopView",
                                                    attributes: ["email": "user@example.com"],
                                                    config: nil) { event in
    if event is RoktEvent.PlacementReady {
        // Placement is ready
    }
}
```

```objective-c
[[MParticle sharedInstance].rokt selectShoppableAds:@"ShopView"
                                          attributes:@{@"email": @"user@example.com"}
                                             config:nil
                                            onEvent:^(RoktEvent * _Nonnull event) {
    if ([event isKindOfClass:[RoktPlacementReady class]]) {
        // Placement is ready
    }
}];
```

For the full event type reference, see [MIGRATING.md](../../MIGRATING.md).

## Session management

Rokt sessions are managed automatically: placements shown to the same user share one session, and the session survives app restarts. No session code is needed for a normal single-user app.

The kit does **not** end the Rokt session when the mParticle user changes. A login or logout is not a reliable signal that a different person is present — a single customer's MPID can move mid-journey, for example anonymous on the payment page and known on the confirmation page — and acting on it would split sessions for every partner on this kit rather than only shared-device ones.

### Self-service terminals (kiosks, shared devices)

Where a queue of unrelated customers uses one device, each transaction should be its own session. Call `clearSession` at the transaction boundary so the next customer starts fresh:

```swift
// The customer has finished at the terminal; the next person starts fresh.
MParticle.sharedInstance().rokt.clearSession()
```

The kit forwards this straight to the Rokt SDK. Because there is no automatic reset, this call is what separates one customer from the next — logging the user out or identifying the next customer does not do it on its own.

Notes:

- **When to call it:** at the boundary between customers, not between screens within one customer's journey. Two placements shown to the same customer are meant to share a session.
- **When the new session begins:** on the next `selectPlacements` call. `clearSession` only ends the current session.
- **Buffered events are not lost:** queued analytics events are flushed before the session is dropped, so the departing customer's activity stays attributed to them.
- **Calling it is always safe:** repeated calls are idempotent, and with no active session there is no session state to clear.
- **Session hand-off:** this also clears the id returned by `getSessionId`, so a WebView hand-off must be re-established afterwards.
- **Experience caching:** avoid enabling Rokt experience caching on shared terminals — a cached experience belongs to the customer it was fetched for.

## Platform Support

| Platform | Minimum Version |
| -------- | --------------- |
| iOS      | 15.0            |
| tvOS     | 15.0            |

## Documentation

- [Rokt mParticle Integration](https://docs.rokt.com/developers/integration-guides/rokt-ads/customer-data-platforms/mparticle/)
- [mParticle Apple SDK Documentation](https://docs.mparticle.com/developers/sdk/ios/)

## Issues

Please report bugs and feature requests to the [mparticle-apple-sdk](https://github.com/mParticle/mparticle-apple-sdk/issues) repository. This mirror repository is not actively monitored for issues.

## License

[Apache License 2.0](http://www.apache.org/licenses/LICENSE-2.0)
