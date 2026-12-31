# MenuScan

Scan-to-order menus for restaurants, bars and cafés. Diners scan the code on
their table, order from their phone and watch the order progress. Restaurants run
menus, tables, orders and teams from one console. Many businesses share one
installation, each seeing only its own data.

Built with Flutter and Supabase.

## Try it

No backend or account needed:

```bash
git clone https://github.com/Code-nerding/menuscanning.git
cd menuscanning
flutter pub get
flutter run -d chrome
```

This starts a demo with a sample restaurant. Order something, then open
**Account → Manage a restaurant** to accept and serve it.

## What it does

**Diners**
- Scan with any phone camera, or in the app; no account needed to order
- Search and filter by diet and allergens
- Choose sizes, sides and extras, tip, and spend loyalty points
- Follow the order live, then review the dishes
- Read recent menus offline, or save one as PDF
- English, French and Kinyarwanda

**Restaurant teams**
- Live order board with kitchen tickets
- Menu editor with photos, video, choices and translations
- Printable table codes that can be replaced if they leak
- Sales insights, best sellers and promotions to diners who opted in
- Owner, manager and staff roles, with an audit trail of payments

**The platform**
- Many businesses, each with several restaurants, currencies and tax rules
- Tenant isolation, pricing and plan limits enforced by the database
- Free, Growth and Scale plans

## Not included yet

Diners pay staff directly: **there is no online payment, subscription billing or
push notification** so far. The [roadmap](docs/roadmap.md) says what each needs.

## Documentation

Start with [docs](docs/README.md): [architecture](docs/architecture.md),
[database](docs/database.md), [roles and plans](docs/tenancy.md),
[development](docs/development.md) and [deployment](docs/deployment.md).

```
lib/src/      app code: domain, data, state, features, widgets
supabase/     migrations and database tests
test/         unit and widget tests
docs/         documentation
```

## License

MIT. The bundled Barlow fonts use the SIL Open Font License, in `assets/fonts/OFL.txt`.
