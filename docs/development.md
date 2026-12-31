# Development

You need Flutter 3.47 or later. PostgreSQL 15+ is only needed for the database
tests.

## Run

```bash
flutter pub get          # also generates the localization code
flutter run -d chrome    # demo mode: sample data, no backend
```

In demo mode you are both a diner and the owner of the sample business. Place an
order from the sample restaurant, then open **Account → Manage a restaurant** to
work it. Restarting resets everything.

To use a real backend, copy `env.example.json` to `env.json` (git ignores it),
fill it in, and run:

```bash
flutter run -d chrome --dart-define-from-file=env.json
```

`PUBLIC_APP_URL` is printed inside table codes. While testing on a phone, set it
to an address the phone can reach.

## Check

```bash
dart format lib test
flutter analyze
flutter test
PGHOST=localhost PGUSER=postgres PGPASSWORD=… bash supabase/tests/run.sh
```

CI runs all of these and builds the web app; a separate workflow builds a release
APK, which takes longer.

If `flutter analyze` crashes on a machine with little memory or a full system
drive, analyze one folder at a time with `dart analyze --cache=<folder> <path>`.

## Change something

**Text diners see** goes in `lib/l10n/app_*.arb`, in every language, then
`flutter gen-l10n`. The console is in English only. The Kinyarwanda and French
texts were written without a native reviewer; have them checked before launch.

**A new rule or column** goes in a new migration, with a test in
`supabase/tests`. New tables need row-level security *and* explicit grants;
Supabase no longer exposes new tables by default. Once a migration has been
applied to a real project, never edit it.

**A new backend call** is added to an interface in
`domain/repositories.dart`, then to both the Supabase and demo versions.

**A new language** needs an ARB file and an entry in `languageNames`.
