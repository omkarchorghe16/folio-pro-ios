# Screens

The web app is `../folio-pro-ui`. Phases: 1 shell and Sectors, 2 portfolio and markets, 3 research and AI analyses,
4 admin and polish.

| Web screen | iOS place | Status | Phase |
|---|---|---|---|
| Sectors | Research, Sectors | Working: US/India list of names only, favorites first, star, Reorder button then drag, pull to refresh | 1 |
| Environment (new, not in the web app) | More, Environment | Working: Dev/Production, address, connection test, demo data | 1 |
| Dashboard | Portfolio tab, Overview | Both markets: value, profit and allocation bars | 2 |
| Portfolio (entries, holdings) | Portfolio tab | Working: totals (Stocks and ETFs valued from holdings, or the typed amount), growth chart, allocation, sector allocation, holdings (add, edit, delete), this month's entries (amounts, add, rename, hide and delete asset types and sub asset types), hide amounts. Web only so far: sector suggestion for a new holding. | 2 |
| US and India watchlists | Watchlists tab | Working: first the names of your lists (stock count, star, Reorder button then drag, saved for the web too), a list opens to its stocks with live prices, add and remove stocks, favorite a stock or list, open the stock page. Web only: column choice | 2 |
| Stock search and stock page | Search tab | Working: US and India search, price, ranges, figures, watchlists holding it, company text, research links. Includes the AI analysis | 2 |
| IPO | Research, IPO | Working: US calendar and India lists by status, favorites first, saved order, filter, mainboard/SME, details, links, AI analysis, drag to reorder (Reorder button). | 3 |
| ETFs | Research, ETFs | Working: US/India types, favorite types first, filter, prices, star a type or ETF, AI analysis of a type and of an ETF. Drag to reorder types and the ETFs of a type (Reorder button). Web only: add types and ETFs, notes, research links per ETF | 3 |
| Crypto | Research, Crypto | Working: your groups of coins, favorite groups first, filter, star a group or coin, AI analysis of each. No prices, as on the web. Drag to reorder groups and coins (Reorder button). Web only: add groups and coins, notes | 3 |
| Mutual Funds | Research, Mutual Funds | Working: types and categories in your saved order, favorite funds and categories, search all funds, a category's funds with sort, fund page (returns, facts, holdings, sectors, managers), AI analysis of a category and a fund, drag to reorder the categories of a type (Reorder button). Web only: reordering funds, fund house filter, top funds and fund houses, sync | 3 |
| Sector and stock AI analyses, with Listen | Research, Sectors (tap a sector); stock page | Working: saved analyses, generate, Listen with pause, open a named stock; a **+** beside each stock or ETF ticker (in the analysis, its heading and the ETF type list) opens a popup to save it to a watchlist of its market, marks the lists that hold it and warns about an unknown ticker (coins have no **+**). The extra sections the prompt asks for (customers, partners, products, raw materials and so on) and the news (headline, publisher, date; no links) show after the fixed parts. Charts are shown as text. Short details of a point (level, share, outlook) show as labelled chips and sentences as paragraphs. Web only: industries' own analyses, adding sectors, PDF, reading speed | 3 |
| Admin (prompts, jobs) | More, Admin | Working: run jobs (each asks first) and checks, view, edit and delete saved AI prompts. Web only: log dashboard and Swagger links | 4 |
| Stock screener | Research, Stock screener | Working: US/India, sector and industry, market cap, P/E, ROE, debt, dividend, growth and margin choices plus free words; saved screens of the same filters show first (no quota); Find stocks asks Gemini or Groq (waits up to about two minutes); each stock opens its page and has a **+** to save it to a watchlist. | 4 |
| Sign in, Register, Forgot password, Choose password | First screens when signed out | Working: email or `admin`; registration needs names, email, password and country and shows the recovery code once; forgot password uses the code (no email); a temporary password forces a new one | 4 |
| Profile (account, security) | More, Account and security | Working: name and email, Face ID lock switch, change password, new recovery code, change email, Sign out. Admin accounts see only the lock and Sign out. No profile editing yet | 4 |
| Settings | none | Out of scope: mock data in the web app | none |
