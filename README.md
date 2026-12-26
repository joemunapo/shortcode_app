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
- Proof of payment images without private details

Dialling is not payment. Only an imported SMS confirms one.

## Tests

```sh
flutter test
flutter test tool/screenshots
```

The second command writes screenshots to `build/evidence`. See
[docs/release-readiness.md](docs/release-readiness.md) for the last review.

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
