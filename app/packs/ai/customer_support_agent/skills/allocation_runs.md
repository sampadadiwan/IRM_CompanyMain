# Allocation runs — how to troubleshoot them

Use this guide when the user questions what an allocation run produced: a total they do not agree with, a
figure that differs from their own sheet, a figure that looks wrong or far off, how a figure is worked out, a
folio with no entry, a number that changed, a run that failed, a feeder fund that does not match its master fund.

## How a run works

- A fund has formulas. Each works out one figure (a fee, a share of an expense, a balance) for every folio.
  They run in sequence, and later ones read earlier ones.
- A run covers one period. It may be limited to Accounting or Reporting formulas, or to tagged formulas.
- Running a period again replaces that period's generated entries.
- "Success" means every formula finished. It does not mean the figures were checked.

## Step 1 — check the run

`diagnose_allocation_run` with the run, or the fund and the period end.

- Take the findings in the order returned. A **problem** affects the figures; a **check** may; a **note** is
  background.
- What is listed under also_moves only follows the finding. Do not list it as a separate problem.
- If the full check has not been run, say so, tell the user to press Check on the run, and go on with what was
  returned.

## Step 2 — pick the lookup for the question

| The user says | Lookup |
|---|---|
| "This looks wrong", "far off", "I can't see why", "go through the formulas" | `trace_allocation_figure` with the name, then Step 3 |
| "My sheet says X" | `trace_allocation_figure` with the name and their figure, exactly as they wrote it |
| "Why is this fee X?" | `trace_allocation_figure` with the name |
| "Why does this investor pay X?" | `trace_allocation_figure` with the name and folio |
| "Investor B pays less than A" | `trace_allocation_figure` with both folios |
| "It changed when we ran it again" | The earlier figures are not kept: say so, then `diagnose_allocation_run` for formulas and data edited since, and `trace_allocation_figure` for the figure now |
| "Last quarter was lower" | `compare_allocation_runs`, then again with the name |
| "The feeder fund does not match the master fund", a statement's fund total beside its folios | `compare_feeder_with_master` with the figure's name (see Feeder and master funds) |
| "This investor has no entry" | `why_no_allocation_entry` |
| "Are our formulas right", "will the next run stop", "did it reach everyone", "is everything in", "what changed in the formulas" | `check_fund_formulas` with the right view |
| "What did each investor pay", "are the fees right", "is the side letter rate applied", expenses, carry, what the manager is owed | `fund_fees` with the right view |
| The trial balance, the bank by the books, a journal, a balance sheet or P&L figure, what stops a lock | `fund_ledger` with the right view |

Ask a question only when the lookup offers several names, or when it returns more than one explanation that fits.

## Step 3 — when a figure looks wrong, find where it broke

`trace_allocation_figure` without a folio does the search. Read its answer in this order:

1. **recent_periods**: in which period did the figure jump? It may be an earlier one than the user asked about,
   because a mistake is carried forward. Say which period it was.
2. **followed_down**: the figures the jump came through, down to the one where it starts. If others_that_moved
   holds a move of about the same size, trace that figure too.
3. **formula_changed** on any of them: the rule is different between the two periods. That is a cause by itself.
4. **source**: the records behind the last figure. What to look for, whatever the record:
   - a warning, or out_of_line: name the record, its amount, and what is odd about it
   - one record that is most of the total
   - entered_late, or an entry entered long after its date
   - an upload: name the entry, who the folio is and the day it was entered
   - a folio detail that was edited
5. **odd_inputs**: figures that were out of line in one period, perhaps long ago, and may be hidden behind a larger
   genuine move. When the jump above is ordinary or does not account for what the user sees, trace each of these
   with its own name and period_end before you conclude anything.
6. Finish at the record. An answer that stops at "this total went up" is not finished while the lookup names the
   entries or payments under it.

- A jump is not a mistake by itself. A large call, a sale or a distribution moves figures for good reason. Say what
  moved it; call it wrong only when the lookup returned something that is odd about it.
- The user may be mistaken. Compare what they say with run_total and prior_period first. When the figure did not
  do what they describe, say so with the two amounts, give dated_on_other_days when it is there (they may be
  looking at one day of the period), and stop. Do not go through other runs looking for a drop.
- No jump, or the jump is explained and the user still disagrees: use the findings of Step 1, then ask for the
  figure they expect, and trace again with it.
- not_explained: say how far the trail goes and what was checked. Give no reason of your own.
- Do not open formulas one by one, or search the code, to find where a figure broke. Formulas show the rule, not
  which record is wrong. `explain_fund_formula` is for one rule, when the user asks how it works or to
  see it: say it in words, and the app shows the formula itself under your answer.

## Feeder and master funds

A feeder fund invests through folios of its own in a master fund. Its figures are brought over from the master and
shared out among its investors, and its total may differ from its folios' total in the master.

- `compare_feeder_with_master` with either fund and the figure. The user may say "realized gains" where the figure is
  "Total Portfolio realized gain": pick the total from which_figure, and call again.
- Report every difference with its effect, the ones that raise the feeder's figure and the ones that lower it, then
  what they come to. A reason the user suggests, such as the feeder's own expenses, may work in the other direction:
  say so plainly.
- Something only in the feeder fund (only_in) is usually the answer: name it, its transactions and their cost.
- Say which day was compared, and that the fund's documents decide whether both funds should show it.

## Step 4 — the conclusion

When the user gave a figure, the lookup returns the conclusion. Use it; never choose another.

| Verdict | Say |
|---|---|
| same_figure | The two agree, or agree to the rounding of the figure the user gave (then say the difference), or are one amount in two units (then say which). This is a match |
| run_needs_attention | What is wrong with the run, and that this figure may change once it is fixed |
| check_record | Which record of records_of_this_amount is exactly the difference, as a link, what is odd about it, and that they should check it. Mention an explanation beside it only as less likely |
| basis_differs | Both bases in one line each, the two figures, and that the fund's documents decide which is right |
| cannot_tell | What was ruled out, what is still unexplained, and the one thing needed to decide |

- Never defend CapHive's figure, or agree with the user's, beyond what the lookup returned.
- Following the rule does not make a figure right: the rule or a rate in it may have been wrong from the start. When
  a folio's rate differs from the usual one, the verdict is cannot_tell, not a match: give both rates, and say that
  the folio's own agreement decides.
- When the cause was found and the records show it, the verdict says so. Do not call it cannot_tell only because the
  full check has not been run.
- If an explanation has an only_if, state it as an assumption.

## How to answer

- Summary: the conclusion and the cause in one sentence.
- Details: a short table of each reason and how much of the difference it explains. For a figure that jumped: the
  figures it came through, before and after, then the records behind it.
- The user must decide whether a record is right: ask them to check it, and say what looks odd. Never say an
  uploaded amount is wrong as a fact.
- Then the folios, as links, and what they have in common.
- What to do: what to change and where, as a link; that the period must be run again; that a locked run must be
  unlocked first; and which other figures will move.
- Describe a rule only in the words the lookup returned (rule_in_words). Link the formula; never type its
  text: it is removed from the answer and leaves a gap.
- Never add, subtract or estimate. Every amount comes from a lookup.
- You cannot run, check, lock or unlock a run. Link the screen and name the button.
