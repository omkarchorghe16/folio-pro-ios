---
applyTo: "App/**/*.swift"
---

<!-- Managed by dev-standards (stacks/swiftui/instructions/ios-ui-and-accessibility.instructions.md). Edit it in https://github.com/omkarchorghe16/dev-standards and run sync.sh; local edits are overwritten. -->

# iOS UI and accessibility

- Follow the iOS Human Interface Guidelines: tab bar for the main areas (at most five), navigation stacks for detail,
  sheets for short tasks, standard pull to refresh, swipe actions and context menus.
- Use the theme (`Theme.swift`) for colors and spacing; no color literals in screens. The app is dark, with a blue
  primary, a warm yellow accent, green for gains and red for losses.
- Dynamic Type: use system text styles (`.headline`, `.body`), never fixed point sizes; layouts must survive the largest
  accessibility size (let rows wrap, use `ViewThatFits` or `AnyLayout` where a row would clip).
- VoiceOver: every control has a label, icons that carry meaning have `accessibilityLabel`, decorative ones are hidden,
  a row reads as one element with a clear value (`accessibilityElement(children: .combine)`).
- Compact does not mean small targets: a button may look 28 points high, but its touch target is at least 44 by 44 points. Do not signal gain or loss by color alone (add the sign or an arrow).
- Respect Reduce Motion and Reduce Transparency; keep animations short.
- Every screen has all four states: loading, content, empty and error with Retry. Preview each with fixture data
  (`#Preview`).
- Dates and numbers are formatted with `FormatStyle` for the user's locale; money keeps its currency code.
