# TripSense iOS build on Codemagic (TestFlight)

Runbook for an agent or developer who has to get the TripSense iOS app building on
**Codemagic** and uploaded to **TestFlight**, using **their own** Apple and Codemagic accounts.
(Tóm tắt: làm lần lượt từng bước bên dưới; các bước 1-4 làm tay trên web, bước 5-6 chạy script.)

What is already in the repo (do not recreate it):

| File | Purpose |
|---|---|
| `codemagic.yaml` (repo root) | Workflows `android-release` and `ios-release` |
| `apps/mobile/tripsense/ios/Runner.xcodeproj/project.pbxproj` | Bundle id and iOS deployment target (15.5) |
| `docs/ios-build/env.example` | Every variable the build needs, with comments |
| `docs/ios-build/codemagic-setup.sh` | Creates the secure variables in Codemagic and runs/diagnoses a build |

## Requirements

* A **paid Apple Developer Program** account (US$99/yr). A free Apple ID cannot sign for TestFlight.
* A Codemagic account (the free plan is enough) connected to GitHub.
* `bash`, `curl`, `ssh-keygen`, `python3` on the machine that runs the script
  (Git Bash is fine on Windows).

## Secrets rules (read first)

* **Never commit** `.env`, `.secrets/`, any `*.p8`, `*.pem`, `*.p12`. `docs/ios-build/.gitignore` already blocks them.
* The `.p8` App Store Connect key can manage the whole Apple account. Each person uses **their own**; do not pass one around.
* `MAPVINA_API_KEY` is **not** provided by this guide. The repository owner (nvErr2312) must put the real
  value in `.env`. Without it the app builds but the map shows no tiles.

## Step 1. Pick the bundle id and register it (Apple Developer)

The bundle id must be globally unique across Apple. `com.tripsense.app` was already taken, so the repo
uses `com.tripsense.travel`. Use your own if that is also taken:

```bash
cd docs/ios-build
./codemagic-setup.sh bundle com.yourcompany.tripsense   # updates Xcode project, Info.plist, codemagic.yaml
```

Then, at <https://developer.apple.com/account/resources/identifiers/list>:

1. **+** → *App IDs* → *App* → Continue.
2. Description `TripSense`, Bundle ID **Explicit** = your bundle id.
3. Capabilities: **tick nothing**. The app only needs location, camera and photo permissions,
   which are plain `Info.plist` strings. (Add Push Notifications / Sign in with Apple only if you add those features.)
4. Register. If Apple says *"Identifier is not available"*, choose another id and repeat.

## Step 2. Create the app record (App Store Connect)

<https://appstoreconnect.apple.com> → *Apps* → **+** → *New App*: platform iOS, name, primary language,
bundle id = the one from step 1, any SKU. No metadata or screenshots are needed for TestFlight.

## Step 3. Add the repo to Codemagic

1. Codemagic → *Add application* → pick the GitHub repo → type **Flutter App**.
2. Choose **Use codemagic.yaml**. The file must exist on the branch you build (default `main`).
3. Note the app id from the URL (`...&app_id=<ID>`), or let the script find it from the repo URL.

## Step 4. Create the App Store Connect API key and the Codemagic integration

1. App Store Connect → *Users and Access* → *Integrations* → *App Store Connect API* → generate a key with
   role **App Manager** (or Admin). Download the `.p8` **once**. Write down the **Key ID** and **Issuer ID**.
2. Codemagic → *Teams* → your team or *Personal account* → *Integrations* → **App Store Connect** → *Connect*.
3. Name it exactly **`tripsense_app_store_connect`** (it is referenced by `codemagic.yaml`), fill Issuer ID,
   Key ID, upload the `.p8`, save.

## Step 5. Fill `.env` and create the build variables (script)

```bash
cd docs/ios-build
cp env.example .env
# edit .env: CODEMAGIC_API_TOKEN (Codemagic > Integrations > Codemagic API), CODEMAGIC_REPO_URL or
# CODEMAGIC_APP_ID, BUNDLE_ID, and MAPVINA_API_KEY (repo owner only)
./codemagic-setup.sh vars
```

`vars` does this for you:

* generates an RSA key in `.secrets/certificate_private_key.pem` and stores it in Codemagic as the secure
  variable `CERTIFICATE_PRIVATE_KEY` (the build needs it to install the distribution certificate it creates);
* stores `MAPVINA_API_KEY`, `TRIPSENSE_API_BASE_URL`, `GOOGLE_SERVICE_INFO_PLIST` when they are set in `.env`;
* puts them in the variable group `tripsense_mobile`, which `codemagic.yaml` imports. Group creation in the UI
  is a paid feature; the API call used by the script works on the free plan.

Keep `.secrets/` safe. If you lose it, run `vars` again after deleting the old
`CERTIFICATE_PRIVATE_KEY` in Codemagic; a new Apple distribution certificate is created
(Apple allows only a few per account, remove unused ones at developer.apple.com → Certificates).

## Step 6. Build

```bash
./codemagic-setup.sh build     # or: ./codemagic-setup.sh all
```

It starts `ios-release`, waits, prints each step's result and, on failure, the tail of the failing step's log.
On success the signed `.ipa` is an artifact of the build and is sent to **TestFlight**
(`publishing.app_store_connect.submit_to_testflight` in `codemagic.yaml`). The build appears in
App Store Connect → TestFlight after Apple finishes processing (usually 5-30 minutes).
Releasing to the public App Store (metadata, screenshots, review) is done by hand in App Store Connect.

## What the iOS workflow does

1. `flutter pub get`, `flutter analyze --no-fatal-infos`, `flutter test`
2. `flutter build ios --config-only` (plugins use Swift Package Manager, so there is no Podfile; `pod install` runs only if one exists)
3. `keychain initialize`, `app-store-connect fetch-signing-files $BUNDLE_ID --type IOS_APP_STORE --certificate-key=@env:CERTIFICATE_PRIVATE_KEY --create`, `keychain add-certificates`, `xcode-project use-profiles`
4. Remove `default-flavor` from `pubspec.yaml` for this build only (iOS has no schemes/flavors)
5. `flutter build ipa --release` with the `--dart-define` values, then upload to TestFlight

## Troubleshooting (all of these were hit while setting this up)

| Message | Cause and fix |
|---|---|
| `Identifier ... is not available` (Apple) | Bundle id taken. Run `./codemagic-setup.sh bundle <new id>` and register it. |
| `No matching profiles found for bundle identifier ... distribution type "app_store"` | The workflow used `ios_signing` without profiles in Codemagic. This repo uses `fetch-signing-files ... --create` instead; make sure step 4 is done. |
| `App Store Connect integration "..." does not exist` | Integration name must be exactly `tripsense_app_store_connect` (step 4). |
| `flutter analyze` exits 1 with only `deprecated_member_use` infos | Newer Flutter deprecates `material.dart`. The workflow uses `--no-fatal-infos`. |
| `No Podfile found` / `Podfile was not generated` | Expected: plugins use Swift Package Manager. Not an error. |
| `The Xcode project does not define custom schemes. You cannot use the --flavor option.` | `default-flavor` in `pubspec.yaml`; the workflow strips it for iOS. |
| `Cannot save Signing Certificates without certificate private key` then `No valid code signing certificates were found` | `CERTIFICATE_PRIVATE_KEY` is missing in group `tripsense_mobile`. Run `./codemagic-setup.sh vars`. |
| `The package product 'maplibre-gl-product' requires minimum platform version 15.5` | iOS deployment target must be ≥ 15.5 (already set in the Xcode project). |
| Distribution certificate limit reached (Apple) | Delete unused *Apple Distribution* certificates at developer.apple.com → Certificates. |
