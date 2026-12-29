# Acme Bank

## Overview
A small demo banking app for iPhone (SwiftUI, iOS 17+) plus the mock backend
it talks to. You sign in, see your accounts on Home, open one to see its
transactions, and open a transaction to see its detail. Nothing here talks to
a real bank; the backend serves two fixed demo customers from JSON files.

## Architecture
```
ios/AcmeBank (SwiftUI app)  --HTTP-->  mock-backend/server.py (stdlib Python)
                                               |
                                        mock-backend/data/*.json
```
- The app keeps its session in memory only (no persistence) — every launch
  starts at Sign In.
- The backend is one Python file using only the standard library; it reads
  `customers.json`, `accounts.json`, `transactions.json` and reloads them on
  `/__reset`.
- Auth is a bearer token returned by `/api/login`, sent as
  `Authorization: Bearer <token>` on every other `/api` call.

## Tech Stack
- iOS app: Swift 5 / SwiftUI, iOS 17 deployment target, built via Xcode 16
- Project generation: XcodeGen (`project.yml` → `AcmeBank.xcodeproj`, both
  git-ignored, regenerate with `xcodegen generate`)
- Backend: Python 3.9+, standard library only (`http.server`), no dependencies
- Backend tests: `unittest` / `pytest` (`pyproject.toml` points pytest at
  `mock-backend/tests`)

## Running Locally
```bash
# Mock backend (listens on http://127.0.0.1:8787)
python3 mock-backend/server.py
curl http://127.0.0.1:8787/health   # sanity check

# iOS app (start backend first)
xcodegen generate
open AcmeBank.xcodeproj   # pick AcmeBank scheme, an iPhone simulator, Run

# iOS app, command line
xcodegen generate
xcodebuild -project AcmeBank.xcodeproj -scheme AcmeBank \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
xcrun simctl install booted build/Build/Products/Debug-iphonesimulator/AcmeBank.app
xcrun simctl launch booted com.acmebank.app

# Tests — backend
python3 -m unittest discover -s mock-backend/tests
# or: pytest   (from repo root; pyproject.toml scopes it to mock-backend/tests)

# Tests — iOS unit tests
xcodegen generate
xcodebuild -project AcmeBank.xcodeproj -scheme AcmeBank \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  CODE_SIGNING_ALLOWED=NO test
```

## Key Directories
| Path | Purpose |
|------|---------|
| `ios/AcmeBank/` | The app: `AcmeBankApp.swift` (entry, Login or Home), `AppConfig.swift` (backend URL resolution), `APIClient.swift` (the 4 backend calls), `Session.swift` (in-memory auth state), `Models.swift`, `Money.swift`/`DateText.swift` (formatting), `Theme.swift`, `Views/` (the four screens) |
| `ios/AcmeBankTests/` | App unit tests |
| `mock-backend/server.py` | The whole backend (stdlib `http.server`) |
| `mock-backend/data/` | `customers.json`, `accounts.json`, `transactions.json` — fixed demo data |
| `mock-backend/tests/` | Backend tests |
| `project.yml` | XcodeGen project definition (source of truth; `.xcodeproj` and `Info.plist` are generated and git-ignored) |
| `.mothership/test-env.json` | How an automated test run starts the app + backend, and the named test accounts |
| `.mothership/journeys/` | Scripted UI journeys (e.g. `sign-in-home.json`) |

## API Conventions
- Base path `/api`; every route except `POST /api/login` requires
  `Authorization: Bearer <token>`.
- `POST /api/login` — `{"username","password"}` → `{"token","customer"}`
- `GET /api/home` — signed-in customer, total balance, accounts
- `GET /api/accounts/<id>` — one account + its transactions (newest first)
- `GET /api/transactions/<id>` — one transaction
- `GET /health` — `{"status":"ok"}`, no auth
- `POST /__reset` — test-only: signs everyone out, re-reads data files; 500 if
  a data file can't be read
- Wrong credentials → 401 `INVALID_CREDENTIALS`; missing/unknown token → 401
  `UNAUTHORIZED`; another customer's resource → 404 (same as not found)
- Money is always whole cents (`balanceCents`, `amountCents`); dates in the
  data are fixed so the app renders identically on every run

## Testing Patterns
- Backend: `unittest`/`pytest` in `mock-backend/tests`, hitting the HTTP
  server directly; use `/__reset` between cases to get a clean state
- iOS: XCTest target `AcmeBankTests`, run through `xcodebuild test` after
  `xcodegen generate`
- End-to-end/UI journeys live in `.mothership/journeys/*.json` — short
  scripted paths (type text, tap, assert) driven against a real simulator;
  account credentials are referenced as `{{account.<alias>.<field>}}` and
  filled in on-device, never written in the repo
- The only two valid sign-ins are `demo.user`/`acme1001` (Premier, 3
  accounts) and `bankuser.one`/`acme1002` (Retail, 4 accounts) — see
  README.md for full account/transaction fixtures

## Coding Conventions
- Every interactive control has an explicit accessibility label and
  identifier (e.g. `login-username`, `home-total-balance`,
  `account-row-acct-3`) — preserve this when touching Views
- Money is formatted like `$4,287.52` / `-$612.34`; dates like `Jun 4, 2026`
  (with time on the Transaction screen) — always via `Money.swift` /
  `DateText.swift`, regardless of simulator locale/timezone
- `AppConfig.swift` resolves the backend URL in this order: `API_BASE_URL`
  env var → `-APIBaseURL` launch arg → `APIBaseURL` Info.plist key →
  `http://127.0.0.1:8787` — don't hardcode URLs elsewhere
- Never hand-edit `AcmeBank.xcodeproj` or the generated `Info.plist`; change
  `project.yml` and run `xcodegen generate`
- Backend stays dependency-free (standard library only) by design

## Git Workflow

> **Default PR target branch: `develop`.** Every feature/refactor/docs PR
> opens against `develop`. PRs are only opened against `qa`, `uat`, or
> `main` for explicit promotion PRs.

**Branch model (`develop` → `qa` → `uat` → `main`):**

| Branch  | Role                                 | Receives PRs from              | Promotes to |
|---------|--------------------------------------|--------------------------------|-------------|
| develop | Default integration branch           | feature branches               | qa          |
| qa      | First quality gate                   | develop (promotion PR)         | uat         |
| uat     | Pre-prod acceptance                  | qa (promotion PR)              | main        |
| main    | Production / release tags            | uat (promotion PR)             | tagged only |

All feature PRs MUST target `develop`. Never open a feature PR against
`qa`, `uat`, or `main`. Promotions happen via dedicated promotion PRs.
