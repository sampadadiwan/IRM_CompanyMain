# Fund ledger, simplified (rework of the ledger screens)

**Branch:** `fund-ledger-simplify`. **Design:** the approved v2 mocks and key changes in
`openspec/changes/fund-ledger-derived/mocks/simplify/` (`README.md` K1–K10, decisions D1–D6, and the
"Every feature today, and where it lives" table, which is the completeness checklist for this change).

## Why

Walking a newcomer through the showcase fund (395 dev / 382 staging) showed the ledger screens are hard to
follow: two kinds of "rule" on two tabs, the offset account set in three places under three names, posting
rules at the bottom of a 4,300-pixel page, the close split across tabs, checks that say Passed/Differs without
saying what was compared, and nine places to navigate. Nobody uses the ledger in production, so the screens
can change freely (fund-ledger screens need no further mock round once the design is approved).

## What changes

| # | Change |
|---|---|
| K1 | **Close the period** is the ledger's home: six steps, finished ones collapsed, open ones with "What to do" |
| K2 | Bank reconciliation in the "as per books / not yet in the bank / as per bank" layout; other checks as "A vs B" |
| K3 | **Accounts** replaces the Mapping tab for every fund; the ledger adds *Filled by* and *Other side* |
| K4 | Each account opens on its **ledger**; How it's filled and Settings are tabs |
| K5 | **How CapHive records events** (posting rules) as Fixed cards, adjustments (splits) under their line |
| K6 | Journals start from **"What happened?"**, each choice with its voucher type (Payment, Receipt, Journal, Contra) |
| K7 | Journals open on your own work (Needs my approval / My drafts) |
| K8 | **One lines component** for the account ledger, the trace panel and All transactions (the Day book) |
| K9 | **Setup** behind a ⚙ button: four questions while off, one settings list once on |
| K10 | One label per site (Tally words in India, Xero / QuickBooks in the US), the accounting term in a tooltip |

Navigation: **Close the period · Statements · Journal vouchers · Accounts** + ⚙ Setup (ledger on);
**Statements · Accounts** + ⚙ Setup (ledger off). Today: Statements · Mapping · Layout · Settings · Ledger →
Overview · Day book · Journal vouchers · Settings.

## What stays

The engine (posting rules, uploads, journals, splits, worked-out-not-stored lines, checks, locking, audit
support), every route that other pages link to (old paths redirect), and every feature listed in the mocks
README §6.

## Data

No migration. Journal kinds gain `receipt`, `journal`, `contra` beside `payment`, `adjustment`, `opening`
(string column; D5). Tally group names are worked out from account type and system job (D6).

## Last step

A companion to `docs/operations/fund_ledger_showcase_fund.md` that explains the same fund through the new screens.
