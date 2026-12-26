---
applyTo: "App/**/*.swift"
---

<!-- Managed by dev-standards (stacks/swiftui/instructions/swiftui-design-system.instructions.md). Edit it in https://github.com/omkarchorghe16/dev-standards and run sync.sh; local edits are overwritten. -->

# SwiftUI design system

Colours and behaviour follow `design-language.instructions.md`; the phone keeps a phone shape and does not copy the
web layout.

- `App/Theme.swift` is the only place with colour values: `background`, `panel`, `panelRaised`, `primary`,
  `primarySolid`, `accent`, `positive`, `negative`, `text`, `muted`, `border`, `scrim`, plus `spacing` (12) and
  `cornerRadius` (10). Set `.tint(Theme.primary)` once at the app root.
- Lists and forms use `.themedScroll()` (theme background, always bounces); inside a popup `.popupScroll()`. Rows use
  `.listRowBackground(Theme.panel)`.
- Font is the system font with text styles: `.title3.weight(.semibold)` popup headings, `.headline` row titles,
  `.footnote`/`.caption` in muted for detail. No fixed sizes.
- Popups use `App/Shared/Popup.swift`: `PopupFrame` (heading, content, buttons bottom right), `.popup`,
  `.confirmPopup`, `.noticePopup`, with `.popupPrimary`, `.popupSecondary`, `.popupDestructive`. No `.alert`,
  `confirmationDialog` or bottom sheet of its own, so every question looks the same.
- Reordering uses `.reorderMode()` (a Reorder/Done button in the navigation bar) with `onMove`, not a permanent Edit
  button.
- Navigation: a tab bar with at most five areas (the last is More), `NavigationStack` for detail, inline titles.
- Favorites are a star button (accent when on) with a label naming the item; favorites sort first.
- A market or category switch is a segmented picker, hidden when there is only one choice.
- States: `ProgressView` with what is loading; `ContentUnavailableView` for empty and for error with Retry; a failed
  refresh keeps the old list and shows the message above it.
- Sensitive figures can be hidden with an eye button (`••••`).
