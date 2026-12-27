# mParticle-SwiftUI

Optional SwiftUI screen-tracking modifiers for the mParticle Apple SDK on iOS 15+ and tvOS 15+.
With `AutoLogPageView` enabled, UIKit pages are tracked automatically. SwiftUI pages need
`.mpScreen` from `mParticle-SwiftUI`. Core `mParticle-Apple-SDK` never imports SwiftUI; add
`mParticle-SwiftUI` for SwiftUI screen tracking and hosting-controller automatic-tracking opt-out
(`.mpNoTrack`).

## Installation

### Swift Package Manager

Add the `mParticle-SwiftUI` product alongside `mParticle-Apple-SDK` from the `mparticle-apple-sdk`
package.

## Usage

### `.mpScreen(_:id:attributes:)`

Attach `.mpScreen` to a SwiftUI screen view to log a named screen visit when the view appears
or when its `id` changes while visible. It claims the hosting controller's appearance cycle so
automatic UIKit tracking does not emit a duplicate event, logs without adding `is_auto_page_view`,
uses the same screen ID pipeline, and never sets the manual switch-off latch.

```swift
import mParticle_SwiftUI
import SwiftUI

struct ProductDetailView: View {
    let productId: String

    var body: some View {
        Text("Product \(productId)")
            .mpScreen("ProductDetail", id: productId, attributes: ["source": "catalog"])
    }
}
```

- `.mpScreen` claims log without adding `is_auto_page_view` and never set the manual switch-off
  latch, so automatic screen tracking remains active on other screens.
- Turning the automatic screen-tracking flag (`AutoLogPageView`) off does not stop `.mpScreen`
  claim views: `.mpScreen` still logs on appearance and `id` changes. Only tracker-driven
  re-emission of a presenter's `.mpScreen` claim after a `.sheet` or `.fullScreenCover` dismissal
  (and session-boundary re-emission) requires `AutoLogPageView` to be enabled; when it is off,
  dismissing a modal does not replay the presenter's `.mpScreen` claim unless SwiftUI itself
  re-fires `.onAppear`.
- Recomposition with the same `name` and `id` does not emit a duplicate screen view.
- Changing `id` while the view remains visible emits a new screen visit.
- When a presenter stays mounted behind a `.sheet` or `.fullScreenCover` (such as an iOS page
  sheet), changing `id` logs a screen visit immediately, updates the suspended claim restored on
  dismissal (when automatic tracking is enabled and not opted out or latched), and rebinds the
  active screen view ID to the presenter until dismissal.
- Foreground reactivation alone does not emit another visit.
- Attach `.mpScreen` to each SwiftUI screen you want tracked, including `AnyView`-erased roots,
  state-only route changes within a single host, or custom screen names.
- On iPad, open multi-column split views (`UISplitViewController` with `isCollapsed == false`) and
  simultaneously active multi-scene windows are not automatically tracked. See
  [iPad Limitations](../README.md#ipad-limitations) in the core SDK README for details.

### `.mpNoTrack(_:)`

Attach `.mpNoTrack()` (or `.mpNoTrack(true)`) to suppress automatic UIKit screen tracking for
the view's hosting controller while keeping manual `MParticle.sharedInstance().logScreenEvent(_:)`
calls working as usual.

```swift
struct InternalSheetView: View {
    var body: some View {
        Text("Internal")
            .mpNoTrack()
    }
}
```

- On a full-screen or navigated excluded screen (root, pushed, or full-screen modal), no
  automatic screen view is logged. When no valid caller-supplied ID or unexpired pending ID
  applies, a single visible screen is resolved, and opt-out is not enabled, a placement reuses
  any matching bound `screen_view_id` on that controller (such as an app-supplied ID bound by
  a manual screen event); only if none matches and inference is not suppressed by a prior
  unresolved screen log does the SDK mint and bind a new `screen_view_id` to that excluded
  screen's controller for that visit. When opt-out is not enabled, a valid caller-supplied
  placement ID is returned as given: when the controller has no exact bound record, it is
  cached briefly as a pending ID rather than bound for the whole visit; once the controller
  has an exact bound record, the caller-supplied ID applies to that call only and the next
  placement without an ID immediately reuses the bound ID.
- Navigating to another visit that resolves to a distinct, nonmatching screen controller does
  not adopt the excluded screen's placement ID: the next screen mints a fresh `screen_view_id`
  when no caller-supplied ID is provided.
- When `.mpNoTrack()` is applied to a non-fullscreen modal sheet (such as `.sheet` or
  `.pageSheet`) presented over a tracked screen while automatic screen tracking
  (`AutoLogPageView`) is active, placements on that excluded sheet that omit a valid
  caller-supplied ID share the underlying presenter's `screen_view_id` by default, provided no
  unexpired pending sheet override ID from an earlier placement on that sheet is active.
