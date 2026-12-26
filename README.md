# Shortcode

Shortcode is an Android app for EcoCash agents. It dials USSD codes and keeps
a daily record on the phone.

Package name: `shortcode.fintraqr.com`

## Features

- Agent to Agent, Cash In, Buy Airtime and Cash Deposit, dialled in one tap
- Smart Paste for numbers, agent codes and amounts
- A Cash In limit, USD 500 to start
- Saved and recent recipients
- EcoCash SMS import by paste or from the Android share list
- Last SMS balance, history and activity, kept on the phone
- Shifts, Cash Out records and an end-of-day report
- Payment proofs with the customer’s full name, amount, time and reference

An incoming Cash Out confirmation adds to the wallet and subtracts from the
cash drawer. No dial is needed. If you already recorded it by hand, Shortcode
matches the reference and amount. If only the amount matches, you choose
whether it’s the same payment.

Only an imported SMS can confirm a payment.

## Tests

```sh
flutter test
flutter test tool/screenshots
```

The second command writes screenshots to `build/evidence`. See
[docs/release-readiness.md](docs/release-readiness.md) for the last review.

## Shortcode Preview on Android

To build the separate ARM64 test app, run this command from the project root
with the local signing configuration in place.

```sh
ORG_GRADLE_PROJECT_shortcodePreview=true flutter build apk --release --flavor preview --build-number=8 --target-platform android-arm64 --split-per-abi --tree-shake-icons --obfuscate --split-debug-info=build/symbols
```

The output is `build/app/outputs/flutter-apk/app-arm64-v8a-preview-release.apk`.
The test package `shortcode.fintraqr.com.preview` has separate storage. Use
the same Android profile for Messages, dialling and Activity. The work
profile and the personal profile do not share saved recipients or history.

Settings → Automatic import asks for read access to SMS. The preview filters
the inbox by the exact sender `+263164USD` and the opt-in time. It checks
while open and catches up when reopened. It skips unknown formats, secrets
and duplicates. Unmatched payments stay out of totals pending review.
Turning it off leaves existing records in place. A new opt-in starts from
that moment. The standard build contains no SMS permission.

## Release Builds

Build the Play Store bundle:

```sh
flutter build appbundle --release --tree-shake-icons --obfuscate --split-debug-info=build/symbols
```

Build split APKs for device testing:

```sh
flutter build apk --release --split-per-abi --tree-shake-icons --obfuscate --split-debug-info=build/symbols
```

Primary outputs:

- `build/app/outputs/bundle/release/app-release.aab`
- `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`

## Signing

Release builds read signing config from `android/key.properties`. This file is
local-only and ignored by git.

## Privacy Policy

Google Play privacy policy:

https://joemunapo.github.io/shortcode_app/privacy-policy/

I: https://play.google.com/apps/internaltest/4700801169860300072
