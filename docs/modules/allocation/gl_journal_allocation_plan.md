# Plan: pull GL journal entries into the allocation engine

Status: built (rule types `AllocateLedgerAccount`, `AllocateLedgerAccountIndividual`; operation `allocate_ledger_accounts.rb`). The formula name is validated against the fund's movement accounts instead of a dropdown. Verified on the dev DB with a real engine run; Warnings built as run check helpers `ledger_accounts_not_double_counted` (pre) and `ledger_journals_in_run` (post). Cucumber scenarios written in `features/funds/ledger/allocate_ledger_account.feature`, not yet run. Related: `financial_statement_lines_rule_type.md`,
`docs/modules/accounting/fund_ledger_technical_mechanism.md`.

## The ask

Journal entries added or uploaded to the fund's GL (audit fees, professional charges for the period)
must be available to the allocation engine, so their period total can be split across investors.

## What exists today

| Piece | Fact |
|---|---|
| GL journals | `FundLedgerJournal` + `FundLedgerJournalLine`: dated, balanced, maker-checker; **only `approved` count**. Lines point at a `FinancialStatementAccount` (not a named account entry). Excel import already exists (`ImportFundLedgerJournal`, journal ref blocks re-import). |
| Allocation of fund-level costs | `AllocateAccountEntry-Name` / `-EntryType` (+ `Individual`) read fund-level `AccountEntry` rows from the **scratch SQLite** by name/type and split them per folio via `AllocateEntry`. |
| Gap | Journals live in their own tables, never copied into the scratch DB, so no rule can see them. Only `AccountEntry` rows with a matching name/type can be allocated. |

## Recommendation: a new rule type, read live, reusing the existing split

New `FundFormula` rule type **`AllocateLedgerAccount`** (shown as "Allocate GL Account"), with an
`Individual` variant for one result per journal instead of one total.

- **Formula name** = the fund's statement account name (picked from a dropdown of
  `FinancialStatementAccount`s, not typed, so a rename cannot silently match nothing).
- **Source** = sum of approved journal lines on that account with `journal_date` in the run period,
  read from the **live DB** (same reason as `GenerateFinancialStatementLines`: the scratch copy holds
  only account entries).
- **Allocation** = build an unsaved fund-level `AccountEntry` (name = formula's entry name, entry type
  = formula's entry type, amount = the summed lines, `reporting_date` = period end) and hand it to the
  existing `AllocateEntry` operation. All the split logic (by commitment, units, folio filters,
  rounding, `explanation`) is reused, not rewritten.
- Produces the same investor-level entries as `AllocateAccountEntry-Name` does, so fees ratios,
  templates and statements need no change.

### Why not the alternatives

| Option | Verdict |
|---|---|
| Copy approved journal lines into `account_entries` on approval | Duplicates data, goes stale on reversal, and risks double counting in statements (mapping rules already read uploaded entries). |
| Add journals to the scratch SQLite and reuse `AllocateAccountEntry` unchanged | Larger blast radius in the engine and the incremental-history logic; journals are tiny, so live reads are cheaper. |
| Let users upload journals as `AccountEntry` rows | Already works today, but bypasses maker-checker and the GL. That is what we are fixing. |

## Behaviour rules (decide before building)

1. **Sign.** Journal lines use the account's natural sign (expense = positive cost). The rule allocates
   the net period amount; a reversal journal nets out automatically.
2. **Only approved journals**, by `journal_date` in the run window. A journal approved after a run
   needs a re-run; show a post-run warning: "N journals approved/dated in this period after the last
   run".
3. **Double count guard.** If the same cost is also an uploaded `AccountEntry` allocated by a
   name-based formula, the investor is charged twice. Add a `PreRunCheck`-style warning when one
   statement account is fed by both paths.
4. **Idempotency.** Re-running replaces results through the engine's existing per-formula delete step.
   Nothing is written to the GL by the allocation.
5. **Opening journal** (kind `opening`) is excluded; it is a balance, not a period movement.
6. **Balance-sheet accounts** (asset/liability/capital) are rejected on the formula form. Only
   movement accounts (expense, income) are allocatable.

## Work breakdown

1. `FundFormula::TYPES`: add `AllocateLedgerAccount`, `AllocateLedgerAccountIndividual`; formula form
   shows the account dropdown for these types; validate the account belongs to the fund and is movement.
2. `AccountEntryAllocation::AllocateLedgerAccounts` (new operation next to `allocate_account_entries.rb`):
   query lines, build the synthetic parent, call `AllocateEntry`. Verify `AllocateEntry` only needs
   name, entry type, amount, date and `fund_id` from the parent (and that an unsaved record is fine).
3. `RunFormula` dispatch for the two new types; keep them out of the statement-only tag logic.
4. Journal-side visibility: on the journal show page, "Allocated to investors in run #N" once a run
   used it; on the formula page, list the journals included.
5. Warnings from rules 2 and 3 above.
6. Docs: add to `allocation_process.md` and the fund ledger user guide, with an FAQ (why a journal did
   not allocate: not approved, outside period, balance-sheet account).
7. Cucumber (not run until asked): approved vs draft journal, reversal netting, period edges, re-run
   replaces, balance-sheet account rejected, two funds isolated, double-count warning.
8. Performance: one grouped SQL sum per formula (`journal_lines` joined to `journals`, filtered by
   fund, status, date range). No loading of `account_entries`.

## Open questions

- One total per formula, or one allocation per journal (the `Individual` variant)? Proposal: both, as
  above.
- Should allocated journals be marked (`allocated_run_id`) so a journal cannot be edited after it
  fed a locked run? Journals are already immutable once approved, so probably not needed.
- Does the user also want the *offset* side (cash/payable) of the journal to flow anywhere? Proposal:
  no, only the P&L line is allocated.
