# Spec Delta

## MODIFIED Requirements

### Requirement: Statement formula
The system SHALL provide a fund formula type that, when run, computes every statement account
of the fund for the run's period from the fund's mapping and writes one fund-level account entry
per account and figure, with entry type "Financial Statement". It SHALL be evaluated once per
fund, not once per investor. For a fund in ledger mode whose statement end date is on or after its
go-live date, the computed figures SHALL also include the derived legs (settles-against legs and
the recipes for calls, collections, distributions, investments, exits and valuations) and the
lines of approved manual journals; for every other fund and period the figures SHALL be computed
exactly as before.

#### Scenario: Lines written as account entries
- **WHEN** a statements run for Q3 2026 completes on a fund with 40 statement accounts
- **THEN** fund-level entries with entry type "Financial Statement", reporting date 30 Sep 2026, exist for those accounts, and no investor-level entries are created

#### Scenario: Ledger fund includes derived legs
- **WHEN** a statements run for Q1 FY27 completes on Alpha AIF I (ledger on from 1 Apr 2026)
- **THEN** the "Financial Statement" entry for Bank is 30.23, made of the opening balance, collections, purchase, exit, distribution, approved journal, audit fee and bank charge legs

#### Scenario: Statements-only fund unchanged
- **WHEN** a statements run completes on a fund with the ledger off
- **THEN** every "Financial Statement" entry equals what it would be without the ledger capability

### Requirement: Completeness warnings
The system SHALL warn, without blocking Lock, when a cumulative entry feeding an account has no
row dated within the period (stale balance), when an account placed on a statement is fed by no
entries, and when an entry is stored both as a running total and as movements. For a fund in
ledger mode it SHALL also run a cash check: the Bank system account's balance at the end date against the
fund's bank statement balance entry (Cash In Hand) on or before that date, warning when they differ
by 1 unit or more (with the direction: more or less cash than expected) and skipping with the reason
when no bank statement balance exists. Locking a set with warnings SHALL ask the user to confirm
them, and when the cash check warns, SHALL require a reason of 10–500 characters, stored and shown
with the lock.

#### Scenario: Stale balance
- **WHEN** Cash is uploaded as a running total whose latest row is 30 Jun 2026 and Q3 2026 statements are generated
- **THEN** Cash shows its 30 Jun 2026 value and a warning names the date of that value

#### Scenario: Account with no entries
- **WHEN** "Accrued expenses" is on the Balance Sheet and no rule feeds it
- **THEN** the line shows 0 and a warning says no entries feed it

#### Scenario: Cash difference
- **WHEN** Alpha AIF I's derived Bank is 30.28 and Cash In Hand at 30 Jun 2026 is 30.23
- **THEN** the cash check warns "difference 0.05 — less cash in the bank than CapHive expects"

#### Scenario: Lock with a cash difference needs a reason
- **WHEN** Ravi locks Q1 FY27 while the cash check warns
- **THEN** the lock popup requires a reason, and after "Bank charges awaited from bank" is entered the set locks and shows the reason

#### Scenario: No bank statement balance
- **WHEN** Alpha AIF I has no Cash In Hand entry on or before 30 Jun 2026
- **THEN** the cash check shows "Skipped — no bank statement balance on or before 30 Jun 2026"

#### Scenario: Statements-only fund has no cash check
- **WHEN** a fund with the ledger off generates statements
- **THEN** no cash check row is shown
