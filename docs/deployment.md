# Deployment

## 1. Supabase

1. Create a project in the region nearest your restaurants.
2. Apply the migrations:

   ```bash
   npx supabase login
   npx supabase init        # creates config.toml, once
   npx supabase link --project-ref <ref>
   npx supabase db push
   ```

3. Under **Authentication**:
   - Turn on **anonymous sign-ins**. Without this, diners cannot order.
   - Keep **Confirm email** on. Invitations rely on verified addresses.
   - Turn on CAPTCHA protection if you see abuse of anonymous sign-ins.
   - Set the **Site URL** to your web address and add it to the redirect URLs.
   - Set up your own SMTP server. The built-in one is only for testing.
4. Run the security and performance advisors and resolve what they report.
5. Check backups. The free tier has limits you should not run a business on.

The app needs the project URL and the **publishable** key. Never put a secret or
`service_role` key in the app.

## 2. Web

Table codes point here, so publish the web app before printing any.

```bash
flutter build web --release --dart-define-from-file=env.json
```

Upload `build/web` to a static host over HTTPS; browsers only allow the camera
there. Every path must serve `index.html`. `web/_redirects` does this on Netlify
and Cloudflare Pages; on Render, add a rewrite from `/*` to `/index.html`.

**Changing `PUBLIC_APP_URL` later breaks every printed code.** Use a domain you
intend to keep.

## 3. Android

1. Replace the placeholder id `com.example.menuscan` in
   `android/app/build.gradle.kts` (and the Kotlin package) with your own. Google
   Play rejects `com.example`, and the id cannot change after release.
2. Create a keystore and `android/key.properties`; git ignores both:

   ```properties
   storeFile=/absolute/path/upload.jks
   storePassword=…
   keyAlias=upload
   keyPassword=…
   ```

3. `flutter build appbundle --dart-define-from-file=env.json`

## 4. iOS

On a Mac, set your bundle id and team in Xcode, then
`flutter build ipa --dart-define-from-file=env.json`. The iOS and macOS projects
have not been built since the toolchain upgrade; expect to check signing.

## Before launch

- [ ] Order from a real phone with a printed code, and serve it in the console
- [ ] Confirm the order appears in the console without a refresh
- [ ] Sign up, reset a password, and delete an account
- [ ] Publish a privacy policy and terms
- [ ] Have the translations reviewed
