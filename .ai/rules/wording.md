# Wording rules

Read this before you add or change any text a person can see: screens, sheets,
errors, reports, shared images and accessibility labels.

We write for an EcoCash agent on a phone with a customer waiting.

## Principles

1. **Say it once, and short.** If the title says it, the line under it must not.
2. **Show the state, not a sentence about it.** A "Waiting for SMS" pill, not a
   paragraph about what dialling means.
3. **One helper line at most,** and only when it prevents a mistake.
4. **Do not explain how the app works.** No mechanisms, no "tap here to".
5. **Do not reassure or promise.** No "nothing was sent", "don't worry" or
   "we'll let you know".
6. **Warn only when something can go wrong now.** "Don't dial again yet." stays.

## Limits

These are limits, not targets.

| Text | Limit |
| --- | --- |
| Title | 5 words, sentence case, no full stop |
| Line under a title, note | 90 characters |
| Button | 1 to 3 words, verb first |
| Status | 1 to 3 words |
| Field label | 4 words |
| Placeholder | An example value |
| Error | What to do, in one sentence |

## Style

- Plain words and British spelling: "dialled", "cancelled".
- Dates are `26 Dec 2026`. Times are `13:37`.
- Money is `USD 25.00` in titles, messages and shared images. Lists and figures
  use `$25.00`. ZWG amounts always show `ZWG`.
- Singular and plural must be right: "1 record", "2 records".
- No "please", no exclamation marks, no long dashes joining sentences.

## Words we use

| Say | Not |
| --- | --- |
| Waiting for SMS | Paid, sent, pending confirmation |
| Confirmed | Successful, verified |
| Recorded | Manual record |
| Unknown | 0.00, for a figure nobody recorded |
| Proof of payment | EcoCash receipt |

## Text that must stay

- Show the full recipient name on payment proofs. Leave out import disclaimers.
- "Shortcode" with the GitHub icon and "joemunapo" on shared images.
- "Not an official EcoCash app." in Settings.
- "Not profit" under commission, and "Not earnings" under float received.

`test/wording_test.dart` fails when a banned phrase comes back.
