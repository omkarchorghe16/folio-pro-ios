# Code map

Keep this file in step with the code: when a screen or service is added, moved or removed, change it here in the same commit
(`scripts/check-docs.sh` checks this).

Both backends are reached through one base address (the web app's nginx, port 8090 in Dev): `/api/v1/...` is
folio-portfolio-api, every other `/api/...` is folio-market-feed-svc. Contracts: each backend's `docs/api-reference.md`.

| Screen | View model | Services | Endpoints |
|---|---|---|---|
| `SectorsScreen` (Research, Sectors) with `SectorRow` | `SectorsViewModel` (state, favorites first, optimistic star) | `SectorsService` (`DemoSectorsService` for demo data) | GET `/api/research/sectors?market=US\|INDIA`; GET `/api/v1/users/1/favorite-sectors/{us\|india}`; PUT `/api/v1/users/1/favorite-sectors/{us\|india}/{id}`; GET `/api/v1/users/1/sector-order/{us\|india}` |
| `WatchlistsScreen` (Watchlists tab: the list names, then `WatchlistStocksScreen` of a list) with `WatchlistRow` | `WatchlistsViewModel` (list choice, prices, re-poll while refreshing, remove, favorites), `AddStockViewModel` (`AddStockSheet`) | `WatchlistsService`, `MarketDataService` (demo versions for demo data) | GET `/api/v1/watchlists?market=US\|INDIA`; POST `/api/market/us` and `/api/market/india` `{symbols, details:false}` answering `{rows, refreshing}` (read only); POST and DELETE `/api/v1/watchlists/{us\|india}/{id}/items`; PUT `…/{us\|india}/favorite-symbols/{symbol}`; PATCH `/api/v1/watchlists/{id}/favorite` |
| `PortfolioScreen` (Portfolio tab: Overview of both markets, or US / India in detail with growth chart and sector allocation) | `PortfolioOverviewModel` (both markets), `PortfolioViewModel` (summary, holdings, prices, value choice, delete; `HoldingRow`, `HoldingTotals`, `PortfolioValuation`, `SectorAllocation` rules) | `PortfolioService`, `MarketDataService` (demo versions for demo data) | GET `/api/v1/users/1/portfolio-entries/{US\|India}/summary`; GET `/api/v1/users/1/stock-holdings/{US\|India}`; GET `/api/v1/users/1/portfolio-value-sources/{US\|India}`, PUT `…/{STOCKS\|ETFS}`; POST `/api/market/us\|india` for prices (read only) |
| `EntryEditorSheet` (Update portfolio) | `EntryFormModel` (this month's amounts; add, rename, hide and delete asset types and sub asset types; `AmountInput`) | `PortfolioService` | GET and PUT `/api/v1/users/1/portfolio-entries/{US\|India}/months/{yyyy-MM}` |
| `HoldingEditorSheet` (add or edit a holding) | `HoldingFormModel` | `PortfolioService`, `SymbolSearchService`, `SectorsService` (demo versions for demo data) | POST, PUT and DELETE `/api/v1/users/1/stock-holdings/{US\|India}[/{id}]`; GET `/api/us/nasdaq/symbols`, `/api/india/nse/symbols`, `/api/research/sectors` |
| `SearchScreen` (Search tab) | `StockSearchViewModel` (both markets, ranking; `StockRef`) | `SymbolSearchService` (demo version for demo data) | GET `/api/us/nasdaq/symbols`, `/api/india/nse/symbols` with `type=EQUITY` |
| `StockScreen` (one stock) | `StockPageViewModel` (values, watchlists holding it; `StockMarketData`, `StockFigures`, `ResearchLinks`) | `StockDataService`, `WatchlistsService` (demo versions for demo data) | POST `/api/market/us\|india` with `details: true` (read only); GET `/api/v1/watchlists?market=`; POST `…/{us\|india}/{id}/items` |
| `AnalysisScreen` (from a sector or the stock page) with `SpeechReader` | `AnalysisViewModel` (saved, generate, re-ask while writing), `AnalysisReport` (sections and narration from `JSONValue`) | `AnalysisService` (demo version for demo data) | GET and POST `/api/research/sectors/{id}/analyses`, `/api/stocks/us\|india/analysis` (POST uses AI quota) |
| `EtfScreen` (Research, ETFs) with its type screen | `EtfViewModel` (types, filter, favorites, prices) | `EtfCatalogService`, `MarketDataService` (demo versions for demo data) | GET `/api/v1/etf-catalog/{us\|india}`; PUT `…/favorites/{id}`, `…/category-favorites/{id}`; analyses `/api/etfs/{us\|india}/analysis`, `/api/etf-types/{us\|india}/analysis` |
| `CryptoScreen` (Research, Crypto) with its group screen | `CryptoViewModel` (groups, filter, favorites) | `CryptoCatalogService` (demo version for demo data) | GET `/api/v1/crypto-catalog`; PUT `…/coin-favorites/{id}`, `…/category-favorites/{id}`; analyses `/api/crypto/analysis` |
| `MutualFundsScreen` (Research, Mutual Funds) with category and fund screens | `MutualFundsViewModel`, `FundListViewModel` (paging, sort); `FundDetail.sections` | `MutualFundService` (demo version for demo data) | GET `/api/mutual-funds/groups`, `…/funds`, `…/funds/{code}`; GET `/api/v1/users/1/mutual-fund-preferences`; PUT `…/favorite-mutual-funds/{code}`, `…/favorite-mutual-fund-categories/{key}`; analyses `/api/mutual-funds/analysis` |
| `IpoScreen` (Research, IPO) with its detail screen | `IpoViewModel` (statuses, favorites, filters); `IpoView` (wording, order, facts, links) | `IpoService` (demo version for demo data) | GET `/api/ipo/us[/{symbol}]`, `/api/ipo/india[/{id}]`; GET `/api/v1/users/1/favorite-ipos/{market}`, `…/ipo-order/{market}`; PUT `…/favorite-ipos/{market}/{id}`; analyses `/api/ipo/{market}/{id}/analysis` |
| `SignInScreen`, `RegisterScreen`, `ForgotPasswordScreen`, `ChoosePasswordScreen`, `RecoveryCodeView`, `PasswordField` (eye button inside every password field), `AccountScreen`, `LockScreen`, `RootGate` (App/Auth, App/RootGate.swift) | `SignInViewModel`, `RegistrationViewModel`, `ForgotPasswordViewModel`, `AccountSecurityViewModel`, `SessionModel`, `AppLock` | `AuthCalls`, `AccountsService`, `AuthorizingTransport`, `KeychainSessionStore`, `DeviceAuthenticator` | POST `/api/v1/auth/login`, `/auth/admin/login`, `/auth/refresh`, `/auth/logout`, `/auth/reset-with-code`; `/registration` (+ GET `/registration/options`); GET `/accounts/me`; POST `/accounts/me/password`, `/me/recovery-code`, `/me/email` |
| `AdminScreen` (More, Admin) with `PromptEditorSheet`, `PlainTextEditor` | `AdminViewModel`, `PromptEditorViewModel`; `AdminAction.all` (mirrors the web list) | `AdminService` (demo version for demo data) | GET, PUT and DELETE `/api/prompts[/{key}]`; POST `/api/digest/run`, `/api/india/nse/sync`, `/api/us/nasdaq/sync`, `/api/mutual-funds/sync`; GET checks |
| `ScreenerScreen` (Research, Stock screener) | `ScreenerViewModel` (filters, sectors and industries, saved screens, asking a provider; `ScreenerFilters`, `ScreenerStock.figures`) | `ScreenerService` (`DemoScreenerService` for demo data) | GET `/api/research/sectors?market=`, `/api/research/sectors/{id}/industries?market=`; POST `/api/screener/saved` (reads only); POST `/api/screener?provider=` (uses AI quota, waits up to about two minutes, so the call has a 150 second timeout) |
| `EnvironmentScreen` (More, Environment) | `AppEnvironmentModel` | none (settings store) | GET `/healthz` (connection test) |
| `MoreScreen`, `ResearchScreen`, `RootTabView` | none (navigation only) | none | none |

## Shared code

| File | Purpose |
|---|---|
| `Sources/FolioKit/Core/APIClient.swift` | Builds requests, sends them through an `HTTPTransport`, decodes answers, maps failures to `APIError` |
| `Sources/FolioKit/Analysis/OpenSections.swift` | The `sections` a provider adds to a stock, ETF or sector analysis (title, text, bullets, table) and its `news` (headline, publisher, date; no links), shown after the fixed parts |
| `Sources/FolioKit/Core/OfflineCache.swift` | `CachingTransport`, `ResponseCache` and `OfflineStatus`: saved answers shown when the backend cannot be reached |
| `Sources/FolioKit/Core/APIError.swift` | Network, server (status, message, `X-Request-ID`) and decoding failures with a user message |
| `Sources/FolioKit/Core/FolioDate.swift` | Parses both backends' date formats |
| `Sources/FolioKit/Core/EnvironmentSettings.swift` | Dev and Production addresses, normalizing, persistence |
| `Sources/FolioKit/Sectors/SectorOrdering.swift` | The saved order with favorites first |
| `Sources/FolioKit/Auth/` | Sign in models, Keychain session store, accounts calls, session with one-at-a-time renewal, Bearer transport, Face ID app lock, form view models |
| `Sources/FolioKit/Core/ListOrder.swift` | Moves rows as a drag reports it; used by every reorder (saved at once, put back if saving fails) |
| `App/Shared/ReorderMode.swift`, `App/Analysis/FactChips.swift` | The Reorder/Done button for drag reorder (`.reorderMode`), and the wrapping chips of an analysis point (`ReportFact`) |
| `App/Shared/SaveToWatchlist.swift`, `Sources/FolioKit/Watchlists/SaveToWatchlistModel.swift` | The "+" beside a ticker and its watchlist picker popup (GET `/api/v1/watchlists?market=`, POST `…/{us\|india}/{id}/items`, symbol search for the unknown-ticker warning) |
| `App/Shared/Popup.swift` | `.popup(item:)`: a centered card over a dimmed page, used by the editors and the list order instead of sheets |
| `App/Theme.swift` | Dark colors of the web app |
