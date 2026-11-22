# Excluding Investors from a Capital Call

**Status:** Brainstorm. Nothing is built yet.
**Date:** 2026-11-22

## 1. What we want

Sometimes a fund manager needs to leave one or more investors out of a capital call. For
example, an LP may have excuse rights for a particular investment, or may be restricted
from investing in a particular sector.

The screen should stay simple:

1. On the capital call, **pick the investors to exclude**.
2. Choose whether **the other investors make up any shortfall**. This is one checkbox. It
   covers both the excluded investors' share and any amount cut because an investor has
   reached the limit of their commitment (section 5).
3. See a **breakdown** of exactly how each investor's final amount was worked out.

The hard part is the arithmetic, and that's what most of this doc covers.

## 2. How a call works out each investor's amount today

A call uses one of three **call bases**:

| Call basis | How each investor's amount is worked out |
|---|---|
| **Percentage of Commitment** | `percentage for their close × their own commitment` |
| **Investable Capital Percentage (ICP)** | `amount to be called × their ICP / 100` |
| **Upload** | The amount comes from the uploaded sheet |

The ICP figure is an account entry, produced by a fund formula, holding each investor's
**share of the fund**. The call uses each investor's latest ICP entry dated on or before
the call's due date. Together, the ICPs add up to 100%.

Code: `CapitalRemittanceCallBasis#call_basis_percentage_commitment` and
`#call_basis_account_entry` (`app/packs/funds/capital_remittances/models/concerns/capital_remittance_call_basis.rb`).

## 3. What changes when someone is excluded

Excluding an investor leaves a **gap**: the amount they would have paid. There are only two
things we can do with it:

- **Leave it.** Everyone else pays what they would have paid anyway. The call collects
  less.
- **Spread it.** The other investors cover the gap in proportion to their own shares. The
  call collects the same total as if nobody had been excluded.

Which is right depends on the situation, not on the call basis, so it's a choice the
manager makes on the call.

### Worked example: the two choices side by side

Four investors. Commitment-% call at **10%**. **C is excluded.**

| Investor | Commitment | Base (10%) | Leave the gap | Spread the gap |
|---|---|---|---|---|
| A | ₹40 cr | ₹4.00 cr | ₹4.00 cr | ₹5.00 cr |
| B | ₹30 cr | ₹3.00 cr | ₹3.00 cr | ₹3.75 cr |
| C | ₹20 cr | ₹2.00 cr | excluded | excluded |
| D | ₹10 cr | ₹1.00 cr | ₹1.00 cr | ₹1.25 cr |
| **Total** | ₹100 cr | ₹10.00 cr | **₹8.00 cr** | **₹10.00 cr** |

An ICP call works the same way, with ICP shares in place of commitments. If A, B, C and D
hold 40%, 30%, 20% and 10% of a ₹10 cr ICP call, the numbers come out exactly as above.

## 4. The "make up any shortfall" option

### 4.1 The checkbox

A call can fall short of its target for two reasons:

- **Excluded investors:** the share an excluded investor would have paid (this section).
- **Capped investors:** the amount cut because an investor would be called above their
  undrawn commitment (section 5).

Both are money the call wanted but can't collect from that investor, and the manager's
question is the same for both: should the others make it up? So there is **one checkbox
for both**, not one for each:

> ☑ **Other investors make up any shortfall**
> *Total stays ₹10.00 cr*

> ☐ **Other investors make up any shortfall**
> *Total drops to ₹7.55 cr. Shortfall ₹2.45 cr: ₹2.00 cr excluded (C), ₹0.45 cr capped (D)*

(These are the numbers from the worked examples in sections 5.3 and 5.4.)

The line underneath comes from the live preview and changes as the manager ticks or
unticks the box, so they see the result rather than having to work out what "rescale"
means. When the box is unticked, the shortfall is always split by source.

**Why not two checkboxes** (one for excluded, one for capped)? Of the four combinations,
only two make sense:

| Cover excluded | Cover capped | Means |
|---|---|---|
| ✅ | ✅ | Collect the full target. Makes sense. |
| ❌ | ❌ | Each investor pays only their own share, and any gap shows as a shortfall. Makes sense. |
| ✅ | ❌ | Cover C's share but not D's. The call still falls short, so covering C achieved nothing. |
| ❌ | ✅ | Don't cover the investor we chose to exclude, but do cover the one who ran out of commitment. Hard to find an LPA that means this. |

The two that make sense are exactly the ticked and unticked states of one checkbox.

### 4.2 Defaults

| Call basis | Default | Why |
|---|---|---|
| ICP (and Foreign ICP or custom bases) | **Ticked** | The manager typed in an amount and expects to receive it. This also matches how excuse rights usually work in an LPA. |
| Percentage of Commitment | **Unticked** | A "10% call" normally means 10% for everyone. |
| Upload | **Hidden** | The upload already decides who pays what. |

Unticking it for ICP is legitimate: the excluded investor's share may be covered elsewhere,
for example by a co-investor or the GP.

Rules for the checkbox:

- **Show it only when the preview finds a shortfall:** at least one investor is excluded
  or capped. Otherwise it does nothing, and showing it invites confusion. Caps can happen
  with nobody excluded (section 5.1), so this is not the same as "someone is excluded".
- **Change the default only if the user hasn't touched it.** If the manager unticks it and
  then switches the call basis, keep their choice.
- **It's a call figure.** Store it on the call, include it in
  `CapitalCall::APPROVAL_FIGURES` (changing it after approval needs re-approval), and
  regenerate every remittance when it changes.

### 4.3 How the gap is spread

**ICP:** the amount to be called is already fixed. Divide each remaining investor's ICP by
the total ICP of the investors still in the call:

```
new share = investor's ICP ÷ (sum of ICP of everyone NOT excluded)
amount    = amount to be called × new share
```

**Percentage of Commitment:** there is no fixed total today, because
`setup_defaults` sets `amount_to_be_called_cents` to 0. So we first work out the total the
call would have collected with nobody excluded, then scale everyone else up by **one
factor for the whole call**:

```
target  = Σ (close % × commitment) for everyone in the call, including the excluded
covered = Σ (close % × commitment) for everyone NOT excluded
factor  = target ÷ covered
amount  = close % × commitment × factor
```

Using one factor keeps different close percentages in the same proportion: an investor in
a 10% close still pays twice as much, relative to commitment, as one in a 5% close. The
other option is to make each close cover only its own excluded investors. That's more
complicated and rarely what an LPA says, so leave it out unless someone asks for it.

**Effect on the investor's own percentage.** In the example, the call says "10%", but A, B
and D are actually called 12.5% of their commitment. Each remittance already stores its
own `percentage`, so the numbers are right. Notices and drawdown reports must show the
**investor's own** % rather than the call-level %. Check the notice templates.

## 5. Capping at the undrawn commitment

### 5.1 The problem

Spreading the gap asks investors for more than their normal share. An investor who has
already drawn most of their commitment may not have enough left. **No one can be called
for more than their undrawn commitment.**

This applies to ICP calls as well as commitment-% calls, and it can happen **with nobody
excluded**: an investor who has drawn nearly all their commitment can be over their limit
on an ordinary 10% call. Spreading an excluded investor's share just makes it more likely.

**The cap itself is not optional.** Whatever the checkbox says, nobody is ever called above
their undrawn commitment. The checkbox only decides what happens to the amount that was
cut.

**Undrawn commitment must include recallable distributions.** If the fund has recallable
distributions, they add back to the undrawn commitment. A cap that ignores them would cut
investors who actually have room.

**This changes existing behaviour.** As far as we can see, today's code does not cap at all,
so existing calls (with no exclusions) may already be calling some investors above their
undrawn commitment. Before building this, check prod data for remittances whose amount
called is more than the investor's undrawn commitment at the time (open decision 6).

### 5.2 The rule

1. Work out each investor's amount after spreading the excluded share, if the box is ticked
   (section 4.3).
2. Any investor whose amount is above their **undrawn commitment** is **capped** at their
   undrawn commitment. This happens whether or not the box is ticked.
3. **Box ticked:** the amount cut off by the cap is **spread over the investors who still
   have room**, in proportion to their base shares.
   **Box unticked:** the amount cut off is not spread. It goes into the shortfall.
4. If spreading pushes someone else over their own cap, repeat steps 2 and 3. Each repeat
   is one **pass**.
5. If nobody has room left, stop and show the remaining amount as a **shortfall** on the
   call.

### 5.3 Worked example with the full breakdown

Same call as before: 10% of commitment, **C excluded, box ticked**. This time **D has only
₹0.55 cr undrawn**.

| Investor | Commitment | Undrawn | ① Base (10%) | ② Share of excluded | ③ After ② | ④ Cap cut | ⑤ Share of capped | **⑥ Final** | **Own %** |
|---|---|---|---|---|---|---|---|---|---|
| A | ₹40 cr | ₹20.00 cr | ₹4.00 cr | +₹1.00 cr | ₹5.00 cr | — | +₹0.40 cr | **₹5.40 cr** | **13.5%** |
| B | ₹30 cr | ₹15.00 cr | ₹3.00 cr | +₹0.75 cr | ₹3.75 cr | — | +₹0.30 cr | **₹4.05 cr** | **13.5%** |
| C | ₹20 cr | — | ₹2.00 cr | −₹2.00 cr | ₹0.00 cr | — | — | **Excluded** | — |
| D | ₹10 cr | ₹0.55 cr | ₹1.00 cr | +₹0.25 cr | ₹1.25 cr | −₹0.70 cr | — | **₹0.55 cr** | **5.5%** |
| **Total** | | | ₹10.00 cr | ₹0.00 cr | ₹10.00 cr | −₹0.70 cr | +₹0.70 cr | **₹10.00 cr** | |

How to read it, column by column:

- **① Base:** what each investor pays with no exclusions (10% × commitment).
- **② Share of excluded:** C's ₹2.00 cr is removed from C and spread over A, B and D in the
  ratio 40 : 30 : 10.
- **③ After ②:** the amount before checking caps.
- **④ Cap cut:** D would be asked for ₹1.25 cr but has only ₹0.55 cr undrawn, so ₹0.70 cr
  is cut.
- **⑤ Share of capped:** the ₹0.70 cr is spread over the investors with room left (A and B)
  in the ratio 40 : 30, giving ₹0.40 cr and ₹0.30 cr.
- **⑥ Final:** what goes on the remittance. The total still equals the target of
  ₹10.00 cr.
- **Own %:** the final amount as a % of the investor's own commitment, which is what their
  notice shows.

If ⑤ had pushed A or B over their own undrawn amount, the table would get a second pair of
columns (**Pass 2: cap cut / share of capped**). If nobody had room left, a **Shortfall**
row would appear under the total.

The columns ②, ④ and ⑤ show only when they apply. With no exclusions and no caps, the
table is just ① and ⑥.

### 5.4 The same call with the box unticked

Nothing is spread. C is still excluded and D is still capped, but nobody makes up either
amount, so columns ② and ⑤ are empty and the gap appears as a shortfall, split by source:

| Investor | Commitment | Undrawn | ① Base (10%) | ④ Cap cut | **⑥ Final** | **Own %** |
|---|---|---|---|---|---|---|
| A | ₹40 cr | ₹20.00 cr | ₹4.00 cr | — | **₹4.00 cr** | **10.0%** |
| B | ₹30 cr | ₹15.00 cr | ₹3.00 cr | — | **₹3.00 cr** | **10.0%** |
| C | ₹20 cr | — | ₹2.00 cr | — | **Excluded** | — |
| D | ₹10 cr | ₹0.55 cr | ₹1.00 cr | −₹0.45 cr | **₹0.55 cr** | **5.5%** |
| **Total called** | | | ₹10.00 cr | | **₹7.55 cr** | |
| **Shortfall** | | | | | **₹2.45 cr** | ₹2.00 cr excluded (C) · ₹0.45 cr capped (D) |

D's cap cut is smaller here (₹0.45 cr, not ₹0.70 cr) because D was not asked to cover any of
C's share first.

### 5.5 Worked example: caps with nobody excluded, two passes

This example shows two things: the checkbox appears even when **nobody is excluded**, and
covering one capped investor can push another over their own cap, so a **second pass** is
needed.

An **ICP call for ₹10 cr**. Nobody is excluded. Two investors are close to fully drawn:
**D has ₹0.55 cr undrawn** and **C has ₹2.03 cr undrawn**.

**Box ticked:**

| Investor | ICP | Undrawn | ① Base | Pass 1: ④ Cap cut | Pass 1: ⑤ Share of capped | Pass 2: ④ Cap cut | Pass 2: ⑤ Share of capped | **⑥ Final** |
|---|---|---|---|---|---|---|---|---|
| A | 40% | ₹20.00 cr | ₹4.00 cr | — | +₹0.20 cr | — | +₹0.04 cr | **₹4.24 cr** |
| B | 30% | ₹15.00 cr | ₹3.00 cr | — | +₹0.15 cr | — | +₹0.03 cr | **₹3.18 cr** |
| C | 20% | ₹2.03 cr | ₹2.00 cr | — | +₹0.10 cr | −₹0.07 cr | — | **₹2.03 cr** |
| D | 10% | ₹0.55 cr | ₹1.00 cr | −₹0.45 cr | — | — | — | **₹0.55 cr** |
| **Total** | 100% | | ₹10.00 cr | −₹0.45 cr | +₹0.45 cr | −₹0.07 cr | +₹0.07 cr | **₹10.00 cr** |

Step by step:

1. **Base:** ₹10 cr split by ICP: ₹4.00, ₹3.00, ₹2.00 and ₹1.00 cr. There are no
   exclusions, so there is no column ②.
2. **Pass 1, cap:** D's ₹1.00 cr is above D's ₹0.55 cr undrawn, so ₹0.45 cr is cut.
3. **Pass 1, spread:** the ₹0.45 cr goes to A, B and C (everyone with room) in the ratio
   40 : 30 : 20, giving ₹0.20, ₹0.15 and ₹0.10 cr.
4. **Pass 2, cap:** C is now at ₹2.10 cr, above C's ₹2.03 cr undrawn, so ₹0.07 cr is cut.
5. **Pass 2, spread:** the ₹0.07 cr goes to A and B (the only ones with room left) in the
   ratio 40 : 30, giving ₹0.04 and ₹0.03 cr.
6. **Check:** A (₹4.24 cr) and B (₹3.18 cr) are well inside their undrawn amounts, so no
   third pass is needed. The total is still ₹10.00 cr.

C's remittance box:

```
Base: 20% ICP of ₹10.00 cr call ................ ₹2.00 cr
+ Share of capped investors (D) — pass 1 ....... ₹0.10 cr
− Capped at undrawn commitment (₹2.03 cr) ...... −₹0.07 cr
= Capital called ............................... ₹2.03 cr
```

A's remittance box:

```
Base: 40% ICP of ₹10.00 cr call ................ ₹4.00 cr
+ Share of capped investors (D) — pass 1 ....... ₹0.20 cr
+ Share of capped investors (C) — pass 2 ....... ₹0.04 cr
= Capital called ............................... ₹4.24 cr
```

**Box unticked:** nothing is spread. D is still capped, because the cap always applies.
C's ₹2.00 cr base is inside C's ₹2.03 cr undrawn, so C is not capped at all.

| Investor | ICP | Undrawn | ① Base | ④ Cap cut | **⑥ Final** |
|---|---|---|---|---|---|
| A | 40% | ₹20.00 cr | ₹4.00 cr | — | **₹4.00 cr** |
| B | 30% | ₹15.00 cr | ₹3.00 cr | — | **₹3.00 cr** |
| C | 20% | ₹2.03 cr | ₹2.00 cr | — | **₹2.00 cr** |
| D | 10% | ₹0.55 cr | ₹1.00 cr | −₹0.45 cr | **₹0.55 cr** |
| **Total called** | | | ₹10.00 cr | | **₹9.55 cr** |
| **Shortfall** | | | | | **₹0.45 cr** capped (D) |

The checkbox line for this call reads:

> ☐ **Other investors make up any shortfall**
> *Total drops to ₹9.55 cr. Shortfall ₹0.45 cr: ₹0.45 cr capped (D)*

### 5.6 Where the breakdown appears

**On the call (preview and after generation):** the table above, one row per investor,
with the totals row and, when the box is unticked or nobody has room left, the shortfall
row split by source. It's the main way the manager checks the call before approving it.

**On each remittance:** a short "How this amount was worked out" box.

For B:

```
Base: 10% of ₹30.00 cr commitment ............. ₹3.00 cr
+ Share of excluded investors (C) .............. ₹0.75 cr
+ Share of capped investors (D) ................ ₹0.30 cr
= Capital called ............................... ₹4.05 cr   (13.5% of commitment)
```

For D:

```
Base: 10% of ₹10.00 cr commitment ............. ₹1.00 cr
+ Share of excluded investors (C) .............. ₹0.25 cr
− Capped at undrawn commitment (₹0.55 cr) ...... −₹0.70 cr
= Capital called ............................... ₹0.55 cr   (5.5% of commitment)
```

For D with the box unticked (section 5.4):

```
Base: 10% of ₹10.00 cr commitment ............. ₹1.00 cr
− Capped at undrawn commitment (₹0.55 cr) ...... −₹0.45 cr
= Capital called ............................... ₹0.55 cr   (5.5% of commitment)
```

For C:

```
Excluded from this call ........................ ₹0.00
```

Fees and rounding are shown as their own lines **below** the capital lines, so the
capital breakdown always adds up on its own:

```
= Capital called ............................... ₹4.05 cr
+ Fees ......................................... ₹0.02 cr
+ Rounding ..................................... ₹0.00 cr
= Total due .................................... ₹4.07 cr
```

**What gets stored:** each remittance keeps its breakdown components (base, share of
excluded, cap cut, share of capped per pass, rounding, plus the original ICP for ICP calls)
in its `json_fields`. The call also stores its shortfall, split by source. The screens and
call notice templates then read the stored figures instead of recalculating them, and the
breakdown always matches the amount actually called.

## 6. Things to get right

### 6.1 Use the same ICP figures on the top and bottom of the division
Each investor's "latest ICP on or before the due date" may come from a **different
reporting date**. The total we divide by must add up exactly those same figures: one per
investor. Never add up every ICP entry in a date range, because that counts an investor
twice when they have entries for several dates.

> Note: the existing `excused_folio_percentage`
> (`app/packs/funds/capital_commitments/models/concerns/commitment_account_entry.rb`) adds up
> every entry in a date range and has exactly this double-counting problem. Don't copy it,
> and it is worth fixing on its own.

### 6.2 Which investors are "in the call"
The totals should cover **investors in the call's selected closes, minus the excluded
ones**.

Today, an ICP call limited to some closes does **not** rescale. The shares of the investors
in those closes add up to less than 100%, so such calls already collect less than the
amount entered. This is a separate question from the checkbox, which only applies when
someone is excluded. We need to choose between two options:

- **Option A: always rescale** over the investors in the call. This is consistent, but it
  changes the amounts on existing close-limited calls if they are recomputed.
- **Option B: leave close-limited calls as they are,** and rescale only for exclusions
  when the box is ticked. This is safer, but keeps the inconsistency.

### 6.3 Work out the totals once per call
Today each remittance looks up its own ICP entry. Spreading the gap and applying caps need
every investor's figures at the same time, so the remittance generator should:

1. load every investor's latest ICP (or commitment and undrawn amount) in **one query**,
   selecting only the columns it needs (`account_entries` is very large);
2. run the spreading and capping in memory over that set;
3. write each remittance's amount and breakdown.

Doing it per remittance would repeat the same query hundreds of times. The cap passes
couldn't be done that way at all, because they depend on everyone's numbers. The undrawn
amount should come from the same figures the commitment screen shows (including
recallable distributions, section 5.1), loaded once for the whole call.

### 6.4 Rounding
The amounts, rounded to cents, may add up to a cent or two more or less than the target.
Give the difference to the largest investor who still has room, and show it as the
**Rounding** line on their breakdown.

### 6.5 Recompute when exclusions change
Remittances are regenerated today only when the percentage, amount or closes change.
Changing the exclusion list **or the checkbox** must also trigger regeneration. Because
the gap and the caps move, **every** remittance must be recomputed, not just the excluded
investor's.

### 6.6 What the excluded investor gets
Two options:

- **No remittance at all.** This is simplest.
- **A zero-amount remittance marked "Excluded".** This leaves a visible record and gives
  the breakdown somewhere to say "Excluded from this call", but it must be kept out of
  notices, generated documents and reminders.

Either way:

- The **Create remittances** journey step
  (`WorkflowChecks::CapitalCall::CreateRemittances`) currently expects a remittance for every
  investor in the closes. It must skip excluded investors, or the step never completes.
- If an investor **already has payments** against their remittance in this call, block the
  exclusion.

### 6.7 Fees
Does excluding an investor remove only the **capital** part, or their **fees** too?
Management fees are often still owed. Proposal: the first version removes the whole
remittance, and the screen says so clearly. Fees are never spread over other investors.

### 6.8 LPA limits on covering for others
Some LPAs cap how much extra an investor can be asked to cover, for example no more than X%
above their own share. Not in the first version. The cap mechanism in section 5 is general,
though: a per-investor maximum could later be added as one more cap, and it would show up
in the same breakdown columns.

### 6.9 Knock-on effects later
If the call funds a specific investment, the excluded investor did not pay for it. Two
things follow:

- Their future ICP should reflect that. This is the fund formula's job, but it needs to
  be checked.
- The portfolio investment's **Excused Folios** (`PortfolioInvestment#excused_folio_ids`)
  should list the same investors, so valuations and distributions for that investment are
  shared out correctly. It would help to offer to copy the call's exclusions onto the
  investment.

## 7. The screen, in summary

- **Excluded investors:** a multi-select listing the investors in the selected closes. It
  works like the existing Excused Folios picker on a portfolio investment.
- **"Other investors make up any shortfall":** one checkbox covering both excluded and
  capped investors. It's shown only when the preview finds a shortfall, with the resulting
  total (or the shortfall split by source) underneath (section 4.1).
- **Breakdown table:** the live preview on the call form, and the same table on the call
  after generation (sections 5.3 to 5.5).
- **Remittance breakdown box:** the "How this amount was worked out" lines on each
  remittance and call notice (section 5.6).
- **Approval:** both the exclusion list and the checkbox are approval figures.

## 8. Open decisions

1. **Close-limited ICP calls:** always rescale them (Option A), or leave them as they are
   (Option B)? See 6.2.
2. **Fees:** does exclusion remove fees as well as capital? See 6.7.
3. **Record for the excluded investor:** no remittance, or a zero "Excluded" one? See 6.6.
4. **Link to the investment:** copy the exclusions onto the portfolio investment's Excused
   Folios automatically, offer to, or leave it manual? See 6.9.
5. **Spreading over closes:** is one factor across the whole call enough, or does any LPA
   require each close to cover only its own excluded investors? See 4.3.
6. **Capping existing calls:** check prod data for remittances called above the investor's
   undrawn commitment (including recallable distributions). If there are any, decide
   whether the cap applies to every call from now on, or only to calls created after it
   ships. See 5.1.
