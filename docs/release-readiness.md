# Release readiness: Shortcode refresh

Date: 26 Dec 2026. Version in this branch: 2.0.0+7.

**Device testing in progress.** Both Android builds include automatic import,
Cash Out confirmations and the revised proof. The test package installs
separately. Verify an in-place update through Play internal testing before rollout.

## Muscle memory

| Flow | Old app | New app |
| --- | --- | --- |
| Cash In, saved person | 5 taps and 1 scroll | 4 taps, no scroll |
| Cash Deposit, saved person | 5 taps and 1 scroll | 4 taps, no scroll |

The old app opened the phone dialer, where the agent tapped Call. The new one
runs the code itself.

The first screen, tile order, field order, saved recipients and the bottom Dial
button are the same. No screen or tap was added before dialling.
`test/muscle_memory_test.dart` fails if this changes.

![Old and new, side by side](evidence/old-vs-new.png)

## Screens

All data in these images is made up.

- [Phone, light](evidence/phone-light.png) and [dark](evidence/phone-dark.png)
- [Small phone, 320 wide](evidence/phone-320.png)
- [Tablet, light](evidence/tablet-light.png) and
  [upright, dark](evidence/tablet-portrait-dark.png)
- [Paste, limits, permission off, odd messages, large text](evidence/states.png)
- [Android 15 emulator](evidence/android.png)

`flutter test tool/screenshots` writes full-size copies to `build/evidence`.

## What was checked

| Area | Automated tests | Android 15 emulator |
| --- | --- | --- |
| Dial once, no retry, no double tap | Yes | Code ran on a simulated SIM |
| Phone permission off, phone dialer fallback | Yes | Yes |
| Two SIMs, no SIM | Yes | No |
| Shortcode in the share list for text | Manifest only | Yes, from Google Messages |
| Import: match, duplicate | Yes | Yes |
| Import: conflict, incomplete, unmatched, ZWG | Yes | Unmatched only |
| Smart Paste, USD 500 and 501 | Yes | No |
| Agent to Agent ignores the Cash In limit | Yes | No |
| Open and close shift, report, revisions | Yes | No |
| Proof image: allowed lines only, no metadata | Yes | Shared through Android |
| Records encrypted, back after restart | Restart only | Yes |
| Hide balance, app lock | Yes | No |
| 320 to 1280 wide, on its side, 200% text, dark | Yes | One phone size |

The [device test package](../README.md#android-device-testing) uses local
release signing. The original Play installation is unchanged. A separate
emulator check used a fictional Cash Out in the Android inbox with the
EcoCash sender label. The app confirmed it on reopening. Sharing the same
confirmation twice kept one record.

## Permissions

| Permission | Why |
| --- | --- |
| `CALL_PHONE` | Runs the code when the agent taps Dial EcoCash |
| `READ_PHONE_STATE` | Lists the SIMs to choose the EcoCash line |
| `READ_SMS` | Imports new EcoCash confirmations after consent |

The app asks for phone access on the first dial. If the agent declines, they
can still use the phone dialler.

### Automatic SMS import

Google Play restricts SMS access. Complete the permissions declaration and
obtain approval before release. The [SMS policy](https://support.google.com/googleplay/android-developer/answer/10208820)
lists SMS-based money management as a potential exception. Approval depends
on Google’s review of the app’s core functionality.

Check both **Allow SMS access** and **Skip** on first launch, then deny or
revoke access in Android. Verify that manual import and dialling still work.
Confirm that earlier texts and other senders are ignored and that switching
off stops new reads. Close and reopen the app with a new confirmation in the
inbox. Check that it appears only once.

A proof shows the customer’s full name. Check the preview and the shared PNG.
Both omit phone numbers, agent codes, balances and commission. Check that
the GitHub icon and joemunapo appear on both the proof and the report.

## Known limits

- EcoCash message formats come from the samples in the brief. Other wordings are
  refused or saved for review, never counted. The parser has no verified
  Cash Deposit format. A Cash Deposit dial cannot yet be matched to an SMS.
- No real SIM, carrier or payment was used.
- Agent codes are 4 to 6 digits. No source was found for 7.
- One EcoCash wallet per phone.
- An SMS shared as text has no time. The app uses the matching dial time, or the
  import time, and says so.
- Hide balance does not hide figures on Close shift and the report.
- Records stay on one phone. Uninstalling the app deletes them.
- Android may keep a shared image in the app it was sent to. Shortcode deletes
  its own temporary copy later.

## Before release

1. Use an unused [version code](https://developer.android.com/studio/publish/versioning)
   higher than the latest Play build. The original Pixel installation uses 6.
   Keep the original application ID and verify saved contacts after the update.
2. Check that Settings opens the
   [privacy policy](https://joemunapo.github.io/shortcode_app/privacy-policy/).
   It covers direct dialling, SIM choice, manual and automatic SMS import, encrypted activity,
   separate Android preferences and exported images.
3. Check the Data safety form in Play Console against the same facts.
4. Test on a phone with an EcoCash SIM: one small Cash In and one Cash Deposit,
   done by the agent. Check Cash In import. Get a redacted Cash Deposit
   sample and verify its format and matching before enabling that import.
5. Test a phone with two SIMs, and a tablet without one.
6. Update the Play Store screenshots.
7. Merge. Build with the real key. Release to internal testing first, then a
   staged rollout.

To go back, stop the rollout and ship the old code with a higher build number.
Saved recipients keep working in both.
