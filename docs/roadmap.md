# Roadmap

**On hold, long term (owner, 2026-12-31):** no iOS work until the owner says to start, which will be when the web app is fully
complete. Until then, add what the web gets and the phone lacks to "Long term, after the web app is complete" below, small fixes too.

Where the iOS app stands and what to build next. Start the next session here. Update the status lines in the same commit
that finishes a step (and `docs/screens.md`, `docs/code-map.md`).

## Decisions that still hold

- Native SwiftUI, iOS only; Android later (`docs/android-later.md`). No paid services. Developed on the Mac
  (simulator) and installed on the owner's iPhone from Xcode with a free Apple ID.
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
- The web's portfolio widgets (2026-12-28): company size under Allocation, Rebalance (targets, concentration, themes) and Returns (map,
  gains, risk, growth). The rules are the web's, in `SizeAllocation.swift` and `HoldingInsights.swift`; change them in both apps.
- Research sites as icons (TradingView, Screener, Finology, Yahoo Finance, Google and so on) on the stock page and on stock and ETF analyses (2026-12-28).
- Search tab and stock page: US and India search, price, ranges, figures, watchlists, research links.
- Watchlist editing: add and remove stocks, favorite a stock or list, add from the stock page.
- AI analyses of sectors and stocks, with Listen (system speech). Generating uses provider quota; tested with fakes only.
- One reading order for every analysis, as on the web (business, numbers, peers, price, growth, risks, news); Listen follows the line being read and names table columns once.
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
- Accessibility: an automated audit of tap targets and descriptions, and screenshots at a large text size, since 2026-12-28 also of
  the stock page, a popup, an analysis, the news and the comparison. Fixed then: names broken inside a word and cut figures with very
  large text, blue text and main buttons with too little contrast, and the price now read as one sentence.
- News (2026-12-28, Research): the headlines in the saved analyses of the stocks in your favorite watchlists, newest day first.
- Compare (2026-12-30, Research): two stocks, ETFs, funds or coins, their figures and AI analyses, in a phone layout of its own. An AI
  summary of which one is better is on the web's to-do list and would come to both.
- Mutual funds you bought and sold (2026-12-30): SIPs, lump sums, sales, the splits and the five patterns, in a phone layout of its own; the rules
  are the web's, in `Sources/FolioKit/OwnFunds`; change them in both apps. Writes are tested with fakes only.
- Screener (2026-12-28): filters saved under a name (on this phone), and Compare two for the stocks found.
- Charts in analyses and an analysis as a PDF (2026-12-28).
- iOS 27 (2026-12-28): builds with Xcode 27.3; the UI tests run on iOS 18.6 and 27.3. Fixed there: stretched buttons without text on
  the stock page, and rows with a text field (`LabeledField`) that did not start typing when tapped beside the field.
- 2026-12-28, later: all 22 UI tests pass on iOS 18.6 and 27.3. Fixed: two arrows on a Watchlists row, the backup size on Alerts, the
  schedule on Job switches, Find stocks off-centre, and `check-ios-compile.sh` with Xcode 27. The Reorder button "missing" on ETFs at a
  large text size was a screenshot taken too early; the test now waits for it.
- 2026-12-28, evening: a tap beside a popup closes it; a star on every stock (watchlists, search, screener, stock page); Listen marks
  the word being read; findings and rating bars in the colours of the web, with orange for high risk; rows are dragged by holding them;
  find box and industry analyses in Sectors, own order of funds, sort menus for ETFs, IPOs and screener results, adding crypto groups
  and coins.
- Phone install (2026-12-28): on the owner's iPhone (iOS 27.2.1) with a free Apple ID; the owner tried sign in and Offline use there.
  The signing lasts 7 days, then install it again (`docs/setup-and-run.md`).
- Home Screen widget (2026-12-28): total and day change of each market, small and medium. It shows what the app last loaded and never
  calls the server; "Hide amounts when the app opens" hides them there too. A free Apple ID allows the shared folder (app group).
- Compact phone layout on every page, and `Install on iPhone.command` for installs over Wi-Fi (2026-12-28).
- `foliopro://open` (URL scheme in `project.yml`) opens the app: the QR code of the web app's Admin > iPhone app (2026-12-28).
- App icon (`scripts/make-app-icon.swift`).
- CI on macOS (package tests, coverage gate 80%, docs check, iOS build); UI tests on the simulator with demo data.

## Where we stopped (2026-12-16)

- All planned steps are done, through Admin and polish. `main` was clean and pushed, last feature commit `f12158e` (CI
  passed). The sibling repos (web, both backends, dev-standards) had nothing uncommitted or unpushed.
- Only tested with fakes: saving changes, running Admin jobs, generating analyses.
- Not checked: VoiceOver by hand.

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

1. ~~Home Screen widget with the Portfolio total and day change~~ done (2026-12-28). Still an idea: a Lock Screen widget for one watchlist.
2. **Price alerts as notifications** (needs a backend job; the app only sets the level). Start by listing what the backend has.
3. **Face ID** to open the app is built (an app lock). Still an idea: Face ID to show amounts, next to the existing Hide amounts switch.
4. ~~Share an analysis~~ done as text (2026-12-22) and as a PDF (2026-12-28). Still an idea: a Spotlight search for saved tickers.
5. ~~Screener extras~~ done: last filters (2026-12-27), named filters and Compare two (2026-12-28).
6. ~~Pull the news into one place~~ done (2026-12-28). It is as new as each saved analysis; fresher news would need an endpoint in
   folio-market-feed-svc that asks the news providers without an AI.
7. ~~Quicker offline start~~ done (2026-12-27).
8. **Changes made offline**, sent later: not planned without a way to see that the web changed the same thing meanwhile.

## Long term, after the web app is complete

The owner picks at the start of the next session. Suggested: the sign in work above first, since the other screens depend on
it once the backend requires tokens. Older items:

1. Accessibility: only trying VoiceOver by hand on the iPhone is left (the simulator has no VoiceOver).
2. ~~Shorten the wait before saved data is shown when offline~~ done (2026-12-22, shorter 2026-12-27).
3. Close another known gap (the Portfolio entry gaps are done).

To follow the web app, the simplest first (the owner started it again on 2027-01-01; your mutual funds were built on 2026-12-30):

1. Your mutual funds as on the web since 2026-12-30: large, mid and small cap by the companies each fund holds (`companyMarketCapCrore`;
   the phone still goes by the category), an estimated yearly return for a SIP without a start date, a hint for a wrong date,
   how long each fund is held, and the profit so far instead of a yearly return in the first year (left out of the total's). Rules and
   test cases: `fund-sizes.ts` and `fund-calculations.ts` in folio-pro-ui.
2. Sell a mutual fund by units, by an amount in rupees or everything, with the other figure worked out and what stays in the fund shown
   before saving (web since 2026-12-31, `fund-sale-dialog.component.ts`).
   The same for sold funds: what the units would be worth now, the change since the sale and a result (Good sale, Sold too early, About
   the same, Too soon to say; `fund-sale-review.ts`).
   Two rules of the web since 2026-12-31: the split of the fund money is always the latest value of what is still held (no Invested /
   Current value choice), and at most two decimals everywhere (percentages two, units at most two, money whole).
   The Mutual funds amount of the India portfolio (and the widget) is the live value of the funds still held, with the typed amount as a
   choice (`MUTUAL_FUNDS` in `portfolio-value-sources`); the phone still shows the typed amount.
   Stocks and ETFs too (web since 2026-12-31, `portfolio/holdings/` in folio-pro-ui): Buy (`stock-holdings/{market}/{id}/purchases`), Sell, the sold table (`stock-sales/{market}`, which also
   changes the holding), the split by category, size and sector, companies held more than once and the overlap between US ETFs
   (`POST /api/market/us/etf-holdings`).
   Coming dates of the holdings (web since 2026-12-31): results, ex-dividend days and other dates from `POST /api/market/{us|india}/dates`,
   highlighted within 7 days, with a count in the top bar. The phone could also send a local notification for them.
   Holdings against the S&P 500 or Nifty 50 by period (web since 2026-12-31, `market-comparison.ts`, `POST /api/market/{us|india}/history`).
   Goals with a progress bar (web since 2026-12-31, `portfolio/goals/`, `/api/v1/users/{id}/goals`).
   Portfolio changes of 2027-01-01 on the web: Patterns to learn from for US and India holdings (`portfolio/patterns/`), three more fund patterns, simpler categories, and the AI
   estimate of ETFs without a public report (`GET /api/etfs/{us|india}/splits`, `POST …/splits/analysis`).
   AI analyses on the web since 2027-01-01: Compare with… on every stock, ETF, fund and coin analysis, a header that stays on top while it scrolls, and cards that use their whole width.
   They are drawn first and written second: verdict dials on top, figure tiles, bars for holdings, returns and peers' P/E, tailwinds beside headwinds, risks from high to low,
   and the AI's tables as charts (`shared/components/analysis-visuals/` and `analysis-sections/table-chart.ts` in folio-pro-ui).
   Import from a broker's file (web since 2026-12-31, `portfolio/import/`): `POST /api/ai/holdings-files/{us|india}` reads a file or picture and
   saves nothing; after the person checked the list, `PUT /api/v1/users/{id}/stock-holdings/{market}` with `replaceExisting` replaces the holdings.
   The phone could send a photo or a screenshot straight from Photos. With it, `SiteInfo.swift` needs the new privacy paragraph of the web's
   `site-info.ts`: until then the app's text, that nothing personal goes to an AI model, stays true for the app.
3. Page access with its own iOS switches: take the pages too from `GET /api/v1/accounts/features?platform=IOS` (today only the website
   links come from there, since 2027-01-01; the pages follow the web switches), the choice Web, iOS or Android on the admin's Page access screen (`GET` and `PUT /api/v1/admin/features?platform=`),
   and an admin sees every page, with those hidden from users marked "Off for users".
4. Install the app on the owner's iPhone again when they ask; the installed copy stops opening on 2027-01-04. Then try Your mutual funds
   there with the owner's real funds (only demo data and stub servers so far).
5. Put the two newer points of `swiftui-design-system` (a tap beside a popup closes it; rows are dragged by holding them) into
   `../dev-standards` before the next `sync.sh`, which would overwrite them here.
6. Last run of every job and check (web since 2027-01-01): when each job last ran by hand (`lastManualRunAt` of `GET /api/jobs`) and when each
   check last ran (`GET /api/v1/admin/checks`), and report a check that the app runs (`PUT /api/v1/admin/checks/{check}`).
7. ~~Website icons~~ done (2027-01-01): a fund opens on Groww, Zerodha Coin, 5paisa and ClearTax from its page, every website icon follows the
   admin's iOS switches (keys `link-…` in `GET /api/v1/accounts/features?platform=IOS`), and Page access leaves those keys out. Changing the switches stays on the web.
8. ~~Favorite ETFs on top of the ETFs screen~~ done (2027-01-01), and favorite coins on top of Crypto.

## Known gaps and ideas

- Watchlist columns: built (2026-12-22). The badge of a row goes through the change and the first three other chosen columns (the quote call
  adds `details: true` only when such columns are chosen). List options, **Show as a table** shows all chosen columns as a sortable table (tap a header: ascending, descending, usual order).
- The new screens are tested through their view models and fakes only; no UI test of the popups yet.
  Reordering stocks inside a list does not exist (the backend has no order for it).
- Portfolio targets, limits and picked company sizes are kept on the phone, and the web keeps its own in the browser, so they are set twice.
  To share them, folio-portfolio-api needs to store them per account.
- Never looked at the screens with the owner's real data on the simulator (only demo data and read-only decode checks).
- Git history of the first two commits contains the owner's Mac hostname and LAN IP; harmless, not rewritten.
- ETFs, web only: adding types and ETFs, notes. CSV import and export are left out of the app on purpose (a phone has no file workflow).
- Crypto, web only: notes.
- Mutual Funds, web only: the fund house filter inside a category table, and for your own funds the card with the
  overlap of every two funds. Top funds and fund houses (with each house's funds) are on the phone (2026-12-22).
- Admin: no links to the log dashboard or Swagger.
- Analyses: sectors and industries are added on the web only.
- ~~Default pages~~ done (2027-01-01): ETFs, Crypto, IPO and Sectors open on **Overview** (favorites, top risers and fallers or what is open and
  coming, the latest analyses), with the whole list one tap away under **All**; a search always looks through the list. An item without an analysis
  says "No analysis yet" and lists its ETFs, coins or industries. Left out next to the web: the card with every crypto group (it is under All) and
  the hints for empty favorites.

Since 2026-12-25, as on the web: every analysis has one **Fetch AI** button and the screener **Find stocks**, both asking
Gemini, then Groq; the provider choices (Claude's too) and the Settings choice are gone, one analysis is shown per
subject, and a request no provider can answer says so in plain words.
Since 2026-12-31, as on the web: **Fetch AI** and **Find stocks** are disabled, with the reason, when the saved answer was
written on the current calendar day; an admin can always ask (`AIAnswers.fetchBlock`).
