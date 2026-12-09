# Changelog

All notable changes to this project are documented here. Format: Keep a Changelog; versions follow
SemVer once releases start.

## [Unreleased]

### Added
- Language choice at the very start of the onboarding questionnaire (system language, Русский, English,
  Čeština). The whole app switches immediately; the choice is the profile's language setting (Settings →
  General) and is kept after onboarding. Lessons and AI answers now follow the chosen language instead of
  the system language, and text formatted outside SwiftUI (`L10n.string`) refreshes at once.

### Fixed — first manual test on a Mac
- Labels built from enum values showed raw keys (e.g. `onboarding.age.under18`, `news.type.officialRelease`)
  in onboarding, news, calendar, risk, simulator, planner, settings and other screens:
  `LocalizedStringKey("prefix.\(value)")` makes the value a format argument, so SwiftUI looked up
  `prefix.%@`. All 41 call sites now use `L10n.key(prefix, value)`.
- Sidebar icons: a fixed 20 pt icon box gives every row the same height and alignment; risk and simulator
  use outline symbols like the other sections.
- Empty states (icon, title, explanation) hugged the left edge of Overview, Portfolio, Risk, News, the
  forecast record and the chart cards instead of being centred; on Portfolio the toolbar also slid to the
  middle of the window. All empty states now use `EmptyStateView`, centred in the full width (and filling
  the pane below the portfolio toolbar).
- Dropdowns with a maximum width were centred in it, so the Strategy Lab instrument rows and the
  Simulator, Brokers and filter pickers looked indented; they now align with the rest of the column.
- Portfolio toolbar buttons ("New portfolio", "Add transaction") no longer get truncated in a narrow window.
- `git pull` kept failing on developers' Macs ("Your local changes … Localizable.xcstrings would be
  overwritten"): Xcode rewrites a String Catalog in its own format on every build, even with string
  extraction off. The strings are now generated as `<lang>.lproj/Localizable.strings`
  (`scripts/build_strings.py`), which Xcode never rewrites; `check_l10n.py` parses them back and compares
  every value, and CI fails if building or testing changes any tracked file.
- The window title showed "Trh" on the Market screen while the app was in Russian: a localised window
  title is drawn by AppKit in the system language. Every section and the asset page now keep the product
  name "InvestiQ" as the window title (the asset page shows the instrument name in its own header).
- Broker directory: country names followed the system language ("Německo" in a Russian interface); they
  now follow the app language. Broker cards are compact (legal entity, country, availability in Czechia,
  licence, register check); "Details" expands the supervisor, protection schemes, costs, limits, open
  questions and sources in place.
- The general-information disclaimer stood in the middle of short screens (right after the content) and
  scrolled away on long ones. It is now a quiet, centred footer at the bottom of the main window under
  every section, and at the bottom of the comparison sheet; screens no longer repeat it. A UI test checks
  on all ten sections that it is at the bottom, centred and shown exactly once.
- Settings: the seven tabs no longer fit the tab strip, so labels ran into each other and clicks often
  missed a tab. Settings now has a category list on the left (like System Settings) with full-row click
  targets and the section title above its content; the last opened category is remembered.
- UI test: on a new profile the empty states of Overview, Portfolio and Risk must be centred in the
  content pane and the portfolio toolbar must stay at the top. Another UI test opens every settings category
  with exactly one click and checks it for unresolved keys.
- Guards: `check_l10n.py` rejects interpolated SwiftUI keys and checks every run-time key pattern against
  the catalog; a package test requires an en/ru/cs translation for every enum case used in a run-time key;
  UI tests fail if any visible text is an unresolved key (welcome, all onboarding steps, all ten demo
  sections).

### Phase 7 — Production preparation
- Encrypted backups (`.iqbackup`: authenticated header with Argon2id parameters, AES-256-GCM payload,
  separate passphrase, API keys never included); restore validates integrity and foreign keys, migrates
  older backups, refuses newer ones, keeps the previous encrypted generation, and only then switches.
  Crafted KDF parameters are refused.
- JSON export of all user-entered data (clearly marked as unencrypted); clearing of the market-data cache.
- Internal security audit: silent `try?` on user-data paths removed (ledger hash, value series, CSV export,
  performance chart, transaction editor, file import, settings saves now report failures).
- Performance benchmarks with regression ceilings (ledger, encryption, Argon2id, validation, risk,
  back-test, news).
- Reports: testing, security, performance, accessibility, known limitations, App Store checklist, legal &
  data-licensing review, release/signing/sandbox; README with build, launch, API, AI and backup
  instructions.

### Phase 6 — Optional AI
- `AIProvider` with Apple on-device (macOS 26+), local Ollama (loopback only) and Claude Messages API
  adapters; AI off by default; the app is fully functional without it.
- Explicit consent for external AI, blocked for minors and demo; fixed task list without personal
  financial data; portfolio risk levels only with explicit permission; secret scanning before sending.
- Prompt-injection defences (untrusted-data wrapping, delimiter stripping, detection flags), strict
  schema validation, rejection of advice and invented probabilities, removal of invented links, flags
  for figures not in the input; no tools, answers never stored.
- "Explain with AI" in lessons, news and risk categories; learning question box; Settings → AI.
- Transport: POST support with body hashing in dedup/log keys; plain HTTP only to loopback.

### Phase 5 — News and education (in progress)
- Financial planner: budget (blank fields stay unknown), free cash flow, income/expense ratio, emergency
  fund coverage, income-loss and unexpected-expense what-ifs, savings scenario (nominal and in today's
  money), hypothetical portfolio moves in months of costs, goals; educational notes that never propose an
  amount to invest.
- Simulator: live and historical sessions (forward-only simulated date, no later data), realistic order
  costs (commission, spread, automatic FX conversion with fee), cash and quantity checks, benchmark with
  the same deposits, mistake analysis; strategy lab with fixed weights, contributions, rebalancing rules
  and costs. No rankings, streaks or rewards.
- Fix: cached price history counted as a hit when it covered only the start of a request (could hide
  recent prices); fetched bars are now merged into the cache instead of replacing it.
- Portfolio snapshots can be valued as of a past date (used by historical simulations).
- Education: all 21 mandatory topics as lessons in ru/en/cs (summary, sections, analogy, key points,
  quiz with explanations) on a four-stage learning path; five interactive calculators (compound
  interest, inflation, fees, currency, diversification); progress stored encrypted; finishing the course
  is explicitly not presented as readiness to invest. Lessons are generated from `Content/lessons`, so the
  languages cannot drift apart (checked in CI).
- News: official press releases (ECB, Fed, ČNB RSS) and Finnhub news; explainable classification into 13
  categories and five statement types with uncertainty; deduplication; related instruments and sectors;
  cautious cause-and-effect notes; only headlines and short summaries are kept; demo news.
- Economic calendar: central-bank decisions and statistics releases verified against official pages with
  source links, time zones, tentative/rescheduled status; earnings dates for library instruments.
- Broker directory: six firms relevant for Czechia/EU with only verified facts (legal entity, supervisor,
  licence type, presence in Czechia, investor-compensation scheme and limits where documented, deposit
  insurance shown separately), sources and verification date; unverified facts shown as "not verified";
  alphabetical, no ranking or referral links; broker websites hidden in educational mode.
- Notifications: nine rule types (price moves above a user threshold, earnings, economic events,
  dividends, coupons, bond maturity, risk-level changes, outdated data, provider problems) with lead
  times; factual wording; delivered through macOS notifications only while InvestiQ runs, only after the
  user allows them; each fact is notified once (delivery log, schema v2).

### Phase 4 — Analytics and risk
- Bond analytics (schedules, five day counts, accrued interest, YTM/YTC, durations, convexity, full
  repricing), ETF analysis (cost drag, currency look-through, KID expectation), neutral rule-based
  statuses and an investment thesis worksheet for stocks.
- Statistical forecasting (naive, drift, block bootstrap) with walk-forward validation against a naive
  baseline (MAE, RMSE, MASE, relative MAE, direction, 80/95 % coverage, calibration) and a usefulness
  gate; historical scenario ranges without probabilities; sensitivity grid.
- Append-only forecast ledger with later evaluation and a public forecast record; stale input refused
  unless explicitly confirmed and then flagged.
- Portfolio risk: ten categories with published thresholds, exposures, correlations, historical VaR/CVaR
  (never described as maximum loss), hypothetical stress tests with listed assumptions.
- Risk section and asset analysis cards in the app.
- Fix: bond positions were valued from percent-of-face quotes as if they were per-bond prices; quotes are
  now converted (`qty · quote/100 · face`), and the transaction editor accepts percent-of-face prices.

### Phase 3 — Portfolio accounting
- Ledger (average cost per instrument and currency, partial sales, oversell rejection, capitalised and
  base-currency fees, dividends/coupons with withholding tax, accrued interest, splits, bond redemption,
  multi-currency cash, FX conversions, missing FX → unknown instead of zero).
- Valuation with price/FX effect split, explicit return basis, historical value series (split-aware),
  time-weighted return and XIRR (spreadsheet reference verified).
- Portfolio service with ledger re-validation on add/update/delete, ledger hash, sampled performance series.
- CSV import (preview, per-row errors, `;`/decimal comma, dd.mm.yyyy, idempotent re-import, atomic) and
  export with formula-injection protection.
- Dashboard (all spec §8 metrics, 7 ranges, allocation, rule-based notes, freshness) and Portfolio UI.

### Phase 2 — Market data
- Provider layer (rate limits, retries, dedup, validation, conflict detection, encrypted cache, stale-on-outage).
- Adapters: Alpha Vantage, Finnhub, Twelve Data, FMP, Massive, ECB, CNB, FRED, SEC EDGAR; demo provider.
- Market Explorer, watchlist, comparison, asset details with charts and explainable statistics, provider settings.

### Phase 1 — Foundation
- Encrypted local profiles (Argon2id + AES-GCM + Keychain), Touch ID, auto-lock, onboarding, settings,
  Xcode project, CI (Linux + macOS build + UI tests).

### Phase 0 — Research and architecture
- Environment analysis (Linux dev container, Swift 6.2 via Docker, macOS CI on GitHub `macos-26`).
- Product requirements, architecture, database schema, security design, threat model, data-provider
  research, financial methodology, UI/UX, testing strategy, roadmap, legal notes, ADRs.
- Legal drafts: privacy policy, terms of use, financial risk, data sources and forecast methodology disclosures.
- Reproducible Linux build image (`ci/Dockerfile.linux`) with libsodium 1.0.22 built from the upstream tag.
