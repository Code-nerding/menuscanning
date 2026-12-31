# Architecture

One Flutter app serves two audiences: **diners**, who scan a table code and
order, and **restaurant teams**, who run menus and orders in the console.
Supabase provides Postgres, authentication, live updates and image storage.

```mermaid
flowchart LR
  subgraph App["Flutter app"]
    UI["features/*"] --> State["state/*"]
    UI --> Repos["domain/repositories.dart"]
    State --> Repos
    Repos -.implemented by.-> SB["data/supabase"]
    Repos -.implemented by.-> Demo["data/demo"]
  end
  SB -->|"REST and RPC"| PG[("Postgres: RLS and functions")]
  SB -->|"live changes"| RT["Realtime"]
  SB --> Auth["Auth"]
  SB --> Files["Storage"]
```

## Layers

| Folder in `lib/src` | Holds | May import |
| --- | --- | --- |
| `domain` | Models, cart arithmetic, repository interfaces | nothing else |
| `data` | `supabase` and `demo` implementations, offline menu cache | `domain`, `core` |
| `state` | App-wide `ChangeNotifier`s: `Session`, `Cart`, `Workspace` | `domain` |
| `services` | PDF generation | `domain`, `core` |
| `features` | Screens for `diner`, `console`, `account` | everything above, `widgets` |
| `widgets` | Shared UI, including `AsyncView` and the order `Ticket` | `domain`, `core` |
| `core` | Theme, money, localization, configuration, errors | `domain` enums |

Screens never touch Supabase; they ask a repository. That is what lets the same
screens run on sample data in demo mode and in widget tests.

## Decisions worth knowing

**The database enforces the rules.** Prices, plan limits, roles and order steps
are checked in Postgres. The app repeats some checks to choose which buttons to
show, but a modified client gains nothing.

**Money is integers** in the currency's minor unit, so `1250` is $12.50 and
`6500` is RWF 6,500. `Money.parse` reads input without floating point.
`CartTotals` in Dart and `place_order` in SQL compute the same totals, and both
test suites use the same example cart.

**A QR code is a plain link**, `<app url>/t/<token>`. Any phone camera opens it
in the browser with nothing to install; the in-app scanner reads the same code.
The token is random and can be replaced if a printed code leaks.

**Diners need no account.** Placing an order signs them in anonymously. Creating
an account later upgrades that same session, so orders and points carry over.

**Orders can be retried.** Each attempt carries a `client_ref`; repeating it
returns the first order instead of creating another.

**Order items are snapshots.** Later menu edits do not change past orders.

**Live updates are refetches.** `liveQuery` listens for a change, then reads the
row again. Data always arrives complete, and access rules always apply. It also
refetches after a reconnect.

**Menus work offline.** The last ten menus opened are kept on the device and
marked as saved copies. Ordering needs a connection.

**State is `provider` plus two small widgets.** `AsyncView` handles
loading, errors, retry and refresh for a future; `LiveView` does so for a
stream. Screens do not write that by hand.

## Design

Orange `#FE6D00` marks the next action; dark green carries text and structure.
Anything that is an order looks like a torn paper ticket, on the diner's phone
and on the kitchen screen. Menu pages take the restaurant's own brand colour,
and `textOn` picks readable text for whatever colour that is.
