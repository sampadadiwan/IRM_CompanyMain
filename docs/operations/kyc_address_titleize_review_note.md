# Review note for Shrikant: KYC addresses rewritten on save

Dec 19, 2026. About #2060 (title-case addresses) and #2062 (keep state codes).

**Please review two things:** the fix now in the code, and whether we should rewrite addresses on save at all.

## What it does today

CKYC and KRA send addresses in capitals. #2060 makes them easier to read: `12 MG ROAD, ANDHERI EAST` is saved as
`12 Mg Road, Andheri East`.

It runs as a `before_save` on `InvestorKyc` (`titleize_addresses`), so it applies to **every** changed address, not only
registry ones: typed by an investor or fund staff, or read from a document. The original text is not kept on the KYC.

## The problem

Short capitals that were typed correctly were changed:

| Given | Saved as |
|---|---|
| `12 MG Road, Bengaluru 560001` | `12 Mg Road, Bengaluru 560001` |
| `620 Mignon Lakes, Oberbrunnerside, NJ 20000` | `620 Mignon Lakes, Oberbrunnerside, Nj 20000` |
| `D109, MW` | `D109, Mw` |

Example: an advisor uploads a client's documents, the address is read as "12 MG Road", and the form shows "12 Mg Road".
The KYC no longer matches the document.

This caused 13 of the 18 failures in the Dec 19 Cucumber run, in these files. The run was cut off by a reboot, so there
may be more:

- `features/kyc/kyc_link_advisor_switch.feature` (6)
- `features/kyc/kyc_advisor_doc_extraction.feature` (2)
- `features/kyc/kyc_doc_first_wizard.feature` (2)
- `features/core/custom_fields.feature` (2)
- `features/documents/doc_check_runs.feature` (1)

## The fix to review (not committed yet)

In `InvestorKyc.titleize_address`:

1. **Normally typed addresses are left alone.** Capitals are rewritten only if the address has a word of 4 or more
   letters all in capitals (`ROAD`, `FLAT`). So `12 MG Road, Bengaluru` stays. All-lower-case text is still title-cased.
2. **US state codes keep their capitals** as their own part of the address: `NEWARK, NJ 07102` becomes `Newark, NJ 07102`.

Scenarios A2d and A2e in `features/kyc/kyc_address_titleize.feature` cover these. The existing scenarios there are
unchanged and pass, as do all 13 that failed.

### What it does not solve

- `12 MG ROAD` (all capitals) still becomes `12 Mg Road`; scenario A1 expects that.
- One long capitals word changes the whole address: `HDFC Bank, 12 MG Road` becomes `Hdfc Bank, 12 Mg Road`.
- Addresses already saved as `Mg` or `Nj` are not repaired.

## The bigger question: should we change the address at all?

Any rule here is a guess: code cannot reliably tell initials from words, so the list of exceptions will keep growing.

| Option | Good | Bad |
|---|---|---|
| A. Keep the fix above | Already done; registry text reads better | Still guesses; original text is lost |
| B. Save as given, tidy only on screen | Original is kept; a wrong guess is only cosmetic | Each place that shows an address needs it |
| C. Save as given, no tidying | Simplest; always matches the source | Registry addresses show in capitals |

**Suggestion:** C, or B if the capitals bother users. Both mean removing the `before_save`, the backfill and its
post-deploy steps, and changing the scenarios and CKYC/KRA steps that expect title case.

## Please check

1. Has the backfill (`docs/operations/kyc_address_titleize_backfill.md`) been run on `production_in` or `production_us`?
   If not, **please hold it** until this is decided. It uses `update_columns`, so there is no audit of the old text;
   getting it back would need a database backup.
2. Was there a reason for title case beyond readability, such as a client request?
3. Which option do you prefer: A, B or C?
