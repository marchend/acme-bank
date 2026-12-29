# Acme Bank

A small banking app for iPhone and the mock backend it talks to.

- **The app** (`ios/`) is SwiftUI, iOS 17 or later, black on white. You sign in,
  see your accounts, open one to see its transactions, and open a transaction to
  see its detail.
- **The mock backend** (`mock-backend/`) is one Python file that uses only the
  standard library. It serves two customers from JSON files.

Nothing here talks to a real bank, and nothing needs an account anywhere.

## What you need

| To run | You need |
|---|---|
| The mock backend and its tests | `python3`, version 3.9 or later. Nothing to install. |
| The app | A Mac with Xcode 16 or later, and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`). |

## Run the mock backend

```bash
python3 mock-backend/server.py
```

It listens on `http://127.0.0.1:8787`. Use `--port` to pick another port and
`--quiet` to stop it logging each request. Stop it with Ctrl-C.

Check that it is up:

```bash
curl http://127.0.0.1:8787/health
```

| Method and address | What it does |
|---|---|
| `POST /api/login` | Takes `{"username", "password"}`. Returns `{"token", "customer"}`. |
| `GET /api/home` | The signed-in customer, their total balance and their accounts. |
| `GET /api/accounts/<id>` | One account and its transactions, newest first. |
| `GET /api/transactions/<id>` | One transaction. |
| `GET /health` | `{"status": "ok"}`. No sign-in needed. |
| `POST /__reset` | For tests: signs everyone out and reads the data files again. If a data file cannot be read it answers **500** and changes nothing. |

Every `/api` address except login needs the header `Authorization: Bearer <token>`.

- A wrong username or password is **401** (`INVALID_CREDENTIALS`).
- A missing or unknown token is **401** (`UNAUTHORIZED`).
- An account or transaction that belongs to another customer is **404**, the
  same answer as one that does not exist.

Money is whole cents (`balanceCents`, `amountCents`). Every date in the data is
fixed, so the app shows the same thing on every run.

## The two sign-ins

These are the only two that work. Any other username or password is refused.

| Username | Password | Who | What they have |
|---|---|---|---|
| `demo.user` | `acme1001` | Demo User, a Premier customer | 3 accounts, total $22,615.18 |
| `bankuser.one` | `acme1002` | Bankuser One, a Retail customer | 4 accounts, total $30,830.33 |

**Demo User**

| Account | Type | Ending | Balance | Available |
|---|---|---|---|---|
| Unlimited Chequing | Chequing | 4821 | $4,287.52 | $4,287.52 |
| High-Interest Savings | Savings | 9203 | $18,940.00 | $18,940.00 |
| Platinum Credit Card | Credit card | 1188 | -$612.34 | $9,387.66 |

**Bankuser One**

| Account | Type | Ending | Balance | Available |
|---|---|---|---|---|
| Everyday Chequing | Chequing | 3310 | $1,542.88 | $1,542.88 |
| Rainy Day Savings | Savings | 7765 | $6,120.00 | $6,120.00 |
| Cashback Credit Card | Credit card | 4490 | -$243.10 | $4,756.90 |
| TFSA Investment | Investment | 8821 | $23,410.55 | $23,410.55 |

A credit card's balance is what is owed, so it is negative. Its "Available
credit" is what is left to spend. For every other account the two are equal.

The data lives in `mock-backend/data/`: `customers.json`, `accounts.json` and
`transactions.json`.

## Run the app

Start the mock backend first, then:

```bash
xcodegen generate
open AcmeBank.xcodeproj
```

In Xcode, pick the **AcmeBank** scheme and an iPhone simulator, and press Run.

`AcmeBank.xcodeproj` and `ios/AcmeBank/Info.plist` are generated from
`project.yml` and are not in git. To change an Info.plist key, edit
`info.properties` in `project.yml`: a hand edit to the generated file is erased
the next time the project is generated.

From the command line:

```bash
xcodegen generate
xcodebuild -project AcmeBank.xcodeproj -scheme AcmeBank \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
xcrun simctl install booted build/Build/Products/Debug-iphonesimulator/AcmeBank.app
xcrun simctl launch booted com.acmebank.app
```

(Use the name of a simulator you have: `xcrun simctl list devices available`.)

The session is kept in memory only. Closing the app signs you out, so **every
launch starts at the sign-in screen**.

### Which backend the app talks to

The app uses the first of these that holds an http or https URL:

1. the `API_BASE_URL` launch environment variable
2. the `-APIBaseURL <url>` launch argument
3. the `APIBaseURL` key in Info.plist (set in `project.yml`)
4. `http://127.0.0.1:8787`

A simulator shares the Mac's network, so `127.0.0.1` reaches a backend running
on the Mac. For example, with the backend on port 9100:

```bash
xcrun simctl launch booted com.acmebank.app -APIBaseURL http://127.0.0.1:9100
SIMCTL_CHILD_API_BASE_URL=http://127.0.0.1:9100 xcrun simctl launch booted com.acmebank.app
```

## The screens

| Screen | What is on it |
|---|---|
| Sign in | `Username`, `Password`, `Sign in`. A refused sign-in says "Invalid username or password." When the backend ends a session the app comes back here and says "Your session has ended. Sign in again." |
| Home | "Welcome, <name>", the customer's segment, `Total balance`, one row per account, `Sign out`. |
| Account | `Account type`, `Account number`, `Balance`, `Available` (or `Available credit`), one row per transaction. |
| Transaction | `Description`, `Amount`, `Date`, `Account`, `Category`, `Status`, `Reference`. |

Account and Transaction have a `Back` button at the top left.

### Accessibility labels

Every control has an explicit accessibility label, and everything a screen
shows is in a label, so the app can be read by VoiceOver and driven by a test
that finds things by their label alone.

| Element | Label |
|---|---|
| Text fields | `Username`, `Password` (what was typed is the field's value; a password's is never exposed) |
| Buttons | `Sign in`, `Sign out`, `Back`, `Try again` |
| A titled value | `Title: value`, for example `Total balance: $22,615.18` |
| An account row | name, kind and balance: `Platinum Credit Card, Credit card ending 1188, -$612.34` |
| A transaction row | description, day and amount: `Grocery Mart, Jun 4, 2026, -$86.43` |
| Greeting | `Welcome, Demo User` |
| A message | its own words, for example `Invalid username or password.` |

A row is one button, so its label is the whole row. Tapping it by label needs
the whole label.

Each one also has an accessibility identifier (`login-username`,
`home-total-balance`, `account-row-acct-3`, `transaction-row-txn-7`,
`transaction-amount`, and so on).

Money is always written like `$4,287.52` and `-$612.34`, and dates like
`Jun 4, 2026` (`Jun 4, 2026 at 18:42 UTC` on the Transaction screen), whatever
the simulator's region or time zone.

## Run the tests

The mock backend:

```bash
python3 -m unittest discover -s mock-backend/tests
```

or, if you have pytest, just `pytest` from this folder (`pyproject.toml` points
it at `mock-backend/tests`).

The app's unit tests:

```bash
xcodegen generate
xcodebuild -project AcmeBank.xcodeproj -scheme AcmeBank \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  CODE_SIGNING_ALLOWED=NO test
```

## What is where

```
project.yml          the Xcode project, as XcodeGen reads it
pyproject.toml       tells pytest where the backend tests are
ios/AcmeBank/        the app
  AcmeBankApp.swift    the entry point; Login or Home
  AppConfig.swift      which backend to talk to
  APIClient.swift      the four calls to the backend
  Session.swift        who is signed in (memory only)
  Models.swift         what the backend sends
  Money.swift          money as text
  DateText.swift       dates as text
  Theme.swift          colours, rows, the header bar
  Views/               the four screens
ios/AcmeBankTests/   the app's unit tests
mock-backend/
  server.py            the whole backend
  data/                customers, accounts, transactions
  tests/               its tests
.mothership/         files MothershipCode reads
  test-env.json        how to start this app and its backend for a test run,
                       and the test accounts by name
  journeys/            short scripted paths through the app
    sign-in-screen.json  waits for the sign-in screen and photographs it
    sign-in-home.json    signs in as the primary test account, lands on Home
```

## The test environment

`.mothership/test-env.json` is how a test run starts this product without
anyone setting anything up:

- **The backend.** It starts `mock-backend/server.py` on a port of its
  choosing, waits for `/health`, and calls `/__reset` before each case.
- **The app.** It launches the `AcmeBank` scheme with `API_BASE_URL` pointing at
  that port.
- **The test accounts.** `primary` is `demo.user` and `secondary` is
  `bankuser.one`. Both are marked `"mock": true`, which is the only reason their
  sign-ins may be written in the file: they open nothing but the mock backend in
  this repository. A real account is never written here.

A journey step types an account by name, not by value:

```json
{"action": "type_text", "target": "Password", "text": "{{account.primary.password}}"}
```

The value is filled in on the device when the step runs. `sign-in-home.json` is
the whole pattern: type the username, type the password, tap `Sign in`, check
that the screen says `Welcome`, take a screenshot. A journey for a screen behind
the sign-in starts with the same steps.
