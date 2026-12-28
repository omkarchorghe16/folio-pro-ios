# Roadmap

Where the iOS app stands and what to build next. Start the next session here. Update the status lines in the same commit
that finishes a step (and `docs/screens.md`, `docs/code-map.md`).

## Decisions that still hold

- Native SwiftUI, iOS only; Android later (`docs/android-later.md`). No paid services. Developed and run on the Mac
  (simulator); installing on a phone is postponed by the owner.
- Same backends, unchanged; one base address serves both. Dev now, Production built in but unusable until a hosted https
  backend exists. Sign in, registration, recovery code and a Face ID lock are built (2026-12-20); not yet committed.
- Writes (PUT, POST, DELETE) are tested only with the stub transport, never against the live Dev data. Live checks are
  read only (`FOLIO_LIVE=1`). The repo is public: fixtures use made-up figures, never real portfolio data.
- The owner uses the Portfolio screen most.

## Done

- Shell with five tabs, Environment settings (Dev/Production, connection test, demo data), dark theme.
- Sectors: US and India, favorites first, star toggle.
- Watchlists: US and India, list choice, live prices, read only.
- Portfolio: Overview of both markets; per market totals, growth chart, allocation, sector allocation, holdings with live
  prices; read only.
- Portfolio editing: this month's entries, hide asset types, add/edit/delete holdings; Stocks and ETFs valued from
  holdings unless the typed amount is chosen; hide amounts; add, rename, hide and delete asset types and sub asset types. Writes are tested with fakes only.
- Search tab and stock page: US and India search, price, ranges, figures, watchlists, research links.
- Watchlist editing: add and remove stocks, favorite a stock or list, add from the stock page.
- AI analyses of sectors and stocks, with Listen (system speech). Generating uses provider quota; tested with fakes only.
- ETFs: types with favorites and prices, AI analysis of a type and of an ETF.
- Crypto: groups and coins with favorites and AI analyses.
- Mutual Funds: categories, favorites, search, fund pages and AI analyses.
- IPO: US calendar and India lists, favorites, details, links and AI analyses.
- Stock screener (Research): filters, saved screens, Find stocks with Gemini or Groq, open or save each result.
- Analyses show the open `sections` (customers, partners, products, raw materials and so on) and the news (no links) of stocks, ETFs and sectors.
- Admin: jobs, checks and the AI prompt editor. Jobs and saving are tested with fakes only.
- Lists first on Watchlists (names, then the stocks of a list); Sectors show names only; a shared Reorder/Done button (`App/Shared/ReorderMode.swift`) for drag reorder everywhere; pages always bounce so every page pulls; analysis points show labelled chips and paragraphs (`FactChips`).
- Popups instead of sheets (`App/Shared/Popup.swift`) for the editors and the list order; drag to reorder on Watchlists, Sectors, IPO, ETFs, Crypto and Mutual Funds categories, saved at once like the web app.
- Save to a watchlist from AI analyses: a + beside stock and ETF tickers opens a popup with the market's watchlists.
- Offline: the last answer of each read is kept on the phone and shown, with a banner, when the backend cannot be reached. Since
  2026-12-27 **Offline use** saves everything at once (and once a day), and saved copies show within about 5 seconds, then at once.
- 2026-12-27, from the web: coloured findings, fundamentals, order book, niche and P/E of peers, starred stocks on top of the table,
  notes and to-do lists, alerts, job switches, AI daily use and switches, Copy in the prompt editor. Also: the sector of a new holding
  is filled in, Add to portfolio on the stock page, reading speed, the screener keeps its last filters.
- Accessibility: an automated audit of tap targets and descriptions, and screenshots at a large text size.
- iOS 27 (2026-12-28): builds with Xcode 27.3; the UI tests run on iOS 18.6 and 27.3. Fixed there: stretched buttons without text on
  the stock page, and rows with a text field (`LabeledField`) that did not start typing when tapped beside the field.
- App icon (`scripts/make-app-icon.swift`).
- CI on macOS (package tests, coverage gate 80%, docs check, iOS build); UI tests on the simulator with demo data.

## Where we stopped (2026-12-16)

- All planned steps are done, through Admin and polish. `main` was clean and pushed, last feature commit `f12158e` (CI
  passed). The sibling repos (web, both backends, dev-standards) had nothing uncommitted or unpushed.
- Only tested with fakes: saving changes, running Admin jobs, generating analyses.
- Not checked: VoiceOver by hand; large text on the stock page, analyses and sheets; the contrast, clipping and text
  scaling findings of Apple's accessibility audit.

## Pending since the web app moved on (2026-12-19)

The web app and the backends have real accounts, and the app followed (item 1). folio-portfolio-api refuses calls without a
token (`ALLOW_ANONYMOUS=false`, also the default in its code since 2026-12-26).

1. **Sign in and registration: built.** Sign in (email, or `admin`), registration (names, email, password, country), the recovery
   code shown once, forgot password with the code, a forced password change after an admin's temporary password, Account and
   security (change password, new recovery code, change email, Sign out) and a Face ID lock. Tokens are in the Keychain and renewed
   one at a time. `ALLOW_ANONYMOUS=false` is set in folio-portfolio-api's k8s deployment and compose file (2026-12-22), so an older
   build without sign in gets 401. The token goes on every call of folio-market-feed-svc too (it checks it on all of them; only `GET /api/digest/health` is open). The admin session is renewed like anyone's (the
   service gives the admin a refresh token too; checked 2026-12-22). Date of birth and investment focus are added on the web.
2. **Per user data: done (2026-12-22).** Portfolio and Watchlists have empty states; the saved answers and page switches are removed
   whenever a sign in ends (sign out, expiry, refusal), so the next person never sees the last person's data (tested).
3. **Profile: built (2026-12-22)** with Settings, About, Disclaimer, Privacy and Terms, sign-ins and activity.
4. **Page switches: built (2026-12-22).** `GET /api/v1/accounts/features` (per role) hides the Portfolio, Watchlists and Research tabs and
   the Research rows that are off; a missing or failed list hides nothing. The US/India switches inside Sectors, Stock screener, IPO, ETFs and Watchlists show only the markets left on (one market left: no picker; a market switched off while shown moves to the other).
5. **Save to a watchlist: built (2026-12-22).** The popup has a find box (with more than four lists), a tick box per list (lists that
   hold the stock show ticked and locked) and Save for all ticked lists at once.
6. ~~Stock screener~~ done (2026-12-21): Research, Stock screener.
7. **Admin on the phone: built (2026-12-22):** admin accounts, people and recovery, sign-in activity, page access by role and
   website details. Logs, metrics, architecture, design guide, API coverage, endpoints and feature comparison stay on the web.
8. Sign out, with the refresh token ended on the server.
9. ~~Claude, the paid AI provider for admins~~ done (2026-12-22): More, Admin, AI providers (switch and model); Generate and Find stocks list Claude (paid) for an admin while it is on; `Gemini, then Groq` becomes `Claude, then Gemini, then Groq` for that admin.

## Ideas for the phone (2026-12-21)

Not started; each is small enough for one sitting. They use what a phone has and a web page does not.

1. **Home Screen widget** with the Portfolio total and day change (WidgetKit), and a Lock Screen widget for one watchlist.
2. **Price alerts as notifications** (needs a backend job; the app only sets the level). Start by listing what the backend has.
3. **Face ID** to open the app is built (an app lock). Still an idea: Face ID to show amounts, next to the existing Hide amounts switch.
4. **Share** an analysis: built as text (2026-12-22, a share button on every analysis screen, the system share sheet). Still an idea: PDF, and a Spotlight search for saved tickers.
5. **Screener extras:** the last filters are kept (2026-12-27). Still ideas: save a screen's filters as a named preset, compare two stocks.
6. **Pull the news into one place:** the analyses now carry news; a Today list of news for the stocks in the favorite watchlist.
7. ~~Quicker offline start~~ done (2026-12-27).
8. **Changes made offline**, sent later: not planned without a way to see that the web changed the same thing meanwhile.

## Next, in this order

**To continue on 2026-12-28 (owner), about 25 to 35 minutes for steps 1 to 4:**

1. Finish the UI tests on iOS 18.6 with the iOS 27 fixes (f66c0a4): 10 of 22 passed, the other 12 were stopped before the end.
   All 22 pass on iOS 27.3.
2. ETFs at a large text size on iOS 27: the Reorder button is missing in the screenshot. Find out if it is a real bug or a
   screenshot taken too early, and fix it if it is real.
3. Fix the four small layout flaws (listed under "Known gaps and ideas").
4. Run all UI tests again on iOS 18.6 and 27.3, then commit and push.
5. Install on the owner's iPhone. The owner signs in to Xcode with the free Apple ID, connects the phone and turns on Developer
   Mode; then set `FOLIO_TEAM_ID`, install, and try sign in and Offline use on the phone.
6. Optional: the Home Screen widget (idea 1 above). Check first what a free Apple ID allows for sharing data with a widget.

After that:

The owner picks at the start of the next session. Suggested: the sign in work above first, since the other screens depend on
it once the backend requires tokens. Older items:

1. Finish the accessibility checks above.
2. ~~Shorten the wait before saved data is shown when offline~~ done (2026-12-22, shorter 2026-12-27).
3. Close another known gap (the Portfolio entry gaps are done).

## Known gaps and ideas

- Watchlist columns: built (2026-12-22). Each row shows price and change, then the first three other chosen columns (the quote call
  adds `details: true` only when such columns are chosen). The toolbar button **Show as a table** shows all chosen columns as a sortable table (tap a header: ascending, descending, usual order).
- The new screens are tested through their view models and fakes only; no UI test of the popups yet.
  Reordering stocks inside a list does not exist (the backend has no order for it).
- Portfolio, web only, on hold (owner, 2026-12-26: not now, keep it on this list):
  - **By company size**: large, mid and small cap share of the stocks and ETFs, US and India. An ETF without a known size takes
    the one the person picks.
  - **Portfolio check-up**: target vs actual, concentration check, portfolio map, theme exposure, gain and loss by holding, risk
    level. Growth over time is on the phone already.
  - First: the web keeps targets, limits and size picks in the browser only. To share them with the phone, folio-portfolio-api
    needs to store them per account. The rules to copy are in folio-pro-ui: `insight-calculations.ts` and
    `size-allocation-calculations.ts`.

- Never looked at the screens with the owner's real data on the simulator (only demo data and read-only decode checks).
- Offline use was tested with fakes and demo data, not yet on a phone with the owner's data.
- Phone install not done: the Mac has Xcode 27.3 since 2026-12-27, so what is left is signing in to Xcode with a free Apple ID,
  `FOLIO_TEAM_ID` and Developer Mode on the phone (`docs/setup-and-run.md`).
- Small layout flaws, on iOS 18 and 27: two arrows on a Watchlists row, the backup size out of line on Alerts, the schedule under
  its clock on Job switches, and Find stocks off-centre in its button.
- Git history of the first two commits contains the owner's Mac hostname and LAN IP; harmless, not rewritten.
- ETFs, web only: adding types and ETFs, notes. CSV import and export are left out of the app on purpose (a phone has no file workflow).
- Crypto, web only: adding groups and coins, notes.
- Mutual Funds, web only: reordering funds inside a category, and the fund house filter inside a category table. Top funds and fund houses (with each house's funds) are on the phone (2026-12-22).
- Admin: no links to the log dashboard or Swagger.
- Analyses: no charts, PDF or industry analyses.

Since 2026-12-25, as on the web: every analysis has one **Fetch AI** button and the screener **Find stocks**, both asking
Gemini, then Groq; the provider choices (Claude's too) and the Settings choice are gone, one analysis is shown per
subject, and a request no provider can answer says so in plain words.
