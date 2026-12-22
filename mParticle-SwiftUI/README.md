# mParticle-SwiftUI

Optional SwiftUI screen-tracking modifiers for the mParticle Apple SDK on iOS 15+ and tvOS 15+.
Core `mParticle-Apple-SDK` never imports SwiftUI; add `mParticle-SwiftUI` only when you want
explicit SwiftUI screen naming or per-view automatic-tracking opt-out.

## Installation

### Swift Package Manager

Add the `mParticle-SwiftUI` product alongside `mParticle-Apple-SDK` from the `mparticle-apple-sdk`
package.

## Usage

### `.mpScreen(_:id:attributes:)`

Attach `.mpScreen` to a SwiftUI screen view to log a named screen visit when the view appears
or when its `id` changes while visible. It claims the hosting controller's appearance cycle so
automatic UIKit tracking does not emit a duplicate event, uses the same screen ID pipeline, and
does not trip the native manual screen latch.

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

- Recomposition with the same `name` and `id` does not emit a duplicate screen view.
- Changing `id` while the view remains visible emits a new screen visit.
- When a presenter stays mounted behind a `.sheet` or `.fullScreenCover` (such as an iOS page
  sheet), changing `id` logs a screen visit immediately, updates the suspended claim restored on
  dismissal (when automatic tracking is enabled and not opted out or latched), and rebinds the
  active screen view ID to the presenter until dismissal.
- Foreground reactivation alone does not emit another visit.
- Re-emitting a presenter's `.mpScreen` claim after a `.sheet` or `.fullScreenCover` dismissal
  runs only when automatic screen tracking (`AutoLogPageView`) is enabled. When it is off,
  `.mpScreen` still logs on appearance and `id` changes, but dismissing a modal does not re-emit
  the underlying claim or refresh its `screen_view_id`.
- Use `.mpScreen` for `AnyView`-erased roots, state-only route changes within a single host,
  or custom screen names.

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
