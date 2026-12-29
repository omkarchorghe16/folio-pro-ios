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
  `.compactRow()` (panel color, little space above and below).
- Font is the system font with text styles: `.title3.weight(.semibold)` popup headings, `.subheadline.weight(.semibold)` row titles,
  `.footnote`/`.caption` in muted for detail. No fixed sizes.
- Popups use `App/Shared/Popup.swift`: `PopupFrame` (heading, content, buttons bottom right), `.popup`,
  `.confirmPopup`, `.noticePopup`, with `.popupPrimary`, `.popupSecondary`, `.popupDestructive`. No `.alert`,
  `confirmationDialog` or bottom sheet of its own, so every question looks the same. A tap beside a popup closes it; a form whose
  changes would be lost, or that is saving, sets `.onTapOutsidePopup`.
- Reordering uses `onMove` (hold a row and drag it) and `.reorderMode()` (a Reorder/Done button in the navigation bar that shows
  handles), not a permanent Edit button.
- Navigation: a tab bar with at most five areas (the last is More), `NavigationStack` for detail, inline titles.
- Favorites are a star button (accent when on) with a label naming the item; favorites sort first.
- A market or category switch is hidden when there is only one choice. See Density for where it goes.
- States: `ProgressView` with what is loading; `ContentUnavailableView` for empty and for error with Retry; a failed
  refresh keeps the old list and shows the message above it.
- Sensitive figures can be hidden with an eye button (`••••`).

## Density: a phone page, not a web page

The model is Apple Stocks and the large brokerage apps: a list shows a lot at a glance, and a tap shows the rest.

- **A list of stocks, funds or holdings shows at least nine rows on a 6.1-inch phone.** A row is 44 to 52 points: a name and one
  line of detail on the left, one value, and one colored badge on the right. A UI test counts the rows.
- **Limited data in a row, all of it one tap away.** Never stack more figures under a price. A tap on the badge shows the next figure
  in every row, and the section header names the figure shown.
- **The first screen answers the question.** Totals come first, then the list. Split a long page with a segmented control
  (Holdings, Allocation, Growth) instead of making the person scroll past one part to reach another.
- **The navigation bar holds the page's controls**: a market switch (in place of the title on a tab's first page, a small menu on
  pages below it), sort, AI analysis, and a menu for the rest. A control does not get a list row of its own.
- **Figures sit side by side** in a two-column grid (`FigureGrid`), not one per row. A range is a thin bar; two fit beside each other.
  Parts of a whole are one segmented bar with a legend, not a bar each.
- **Small buttons** (`.buttonStyle(.compact)`): footnote text in a capsule, tap area still 44 points. One solid blue button at
  most on a page. Links to other sites are compact buttons that wrap.
- **Long text is cut** to about four lines with Show more.
- Text sizes: `.title2` for the one main figure, `.subheadline` for row titles and values, `.footnote` and `.caption` for the rest.
  `.largeTitle` is not used. At accessibility text sizes a row stacks and a grid becomes one column.
- Build these from `App/Shared/Compact.swift` (`compactRow`, `CompactStockRow`, `FigureBadge`, `CompactHeader`, `FigureGrid`,
  `StatColumn`, `ExpandableText`); a new screen does not invent its own row.
