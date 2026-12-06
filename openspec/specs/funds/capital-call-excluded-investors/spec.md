# funds/capital-call-excluded-investors Specification

## Purpose
Lets a fund leave chosen investors out of a capital call, decide whether the remaining investors make up the
resulting shortfall, never call an investor above their undrawn commitment, and show how every amount was worked out.

## Requirements

### Requirement: Excluding investors from a call
A user who can create a capital call SHALL be able to choose investors (commitments of the call's fund) to exclude
when creating a Percentage of Commitment or account-entry-based (e.g. Investable Capital Percentage) call. An
excluded investor SHALL get no remittance in that call, and therefore no call notice, reminder or generated
document for it. Exclusions SHALL be fixed once the call is created and shown read-only on edit. The call SHALL
refuse exclusions that are not commitments of its fund ("Excluded investors must be commitments of this fund"),
that are not in a close the call applies to ("Excluded investors must be in the closes this call applies to"),
that leave nobody in the call ("At least one investor must remain in the call"), or that are given for an Upload
call ("Excluded investors can't be used with Upload calls — the upload decides who pays").

#### Scenario: Excluded investor gets no remittance
- **WHEN** a 10% Percentage of Commitment call is created for closes "All" with investor C excluded
- **THEN** remittances are created for A, B and D only, and C has none

#### Scenario: Commitment of another fund refused
- **WHEN** the excluded list contains a commitment of another fund, sent directly to the server
- **THEN** the call is not saved and the form shows "Excluded investors must be commitments of this fund"

#### Scenario: Excluded investor outside the call's closes refused
- **WHEN** a call for "First Close" excludes an investor in "Second Close"
- **THEN** the call is not saved and the form shows "Excluded investors must be in the closes this call applies to"

#### Scenario: Everyone excluded refused
- **WHEN** every investor in the call's closes is excluded
- **THEN** the call is not saved and the form shows "At least one investor must remain in the call"

#### Scenario: Upload call refused
- **WHEN** an Upload call is sent with excluded investors
- **THEN** the call is not saved and the form shows "Excluded investors can't be used with Upload calls — the upload decides who pays"

#### Scenario: Exclusions locked on edit
- **WHEN** a user edits a call that has excluded investors and sends a different excluded list directly
- **THEN** the excluded list is unchanged and the edit form shows the excluded investors read-only

### Requirement: Make up any shortfall
A call SHALL have one setting, "Other investors make up any shortfall", that applies to both excluded investors'
shares and amounts cut by the cap. When on, the amount the call can't collect from excluded or capped investors
SHALL be spread over the investors with undrawn commitment left, in proportion to their base shares, with one
factor across the whole call regardless of close. When off, nothing SHALL be spread and the gap SHALL be reported
as a shortfall split by source. The setting SHALL default to on for account-entry-based calls and off for
Percentage of Commitment calls.

#### Scenario: Excluded share spread
- **WHEN** a ₹10 cr Investable Capital Percentage call over A 40%, B 30%, C 20%, D 10% excludes C with the setting on
- **THEN** A is called ₹5.00 cr, B ₹3.75 cr and D ₹1.25 cr, a total of ₹10.00 cr

#### Scenario: Excluded share not spread
- **WHEN** the same call has the setting off
- **THEN** A is called ₹4.00 cr, B ₹3.00 cr and D ₹1.00 cr, and the call shows a shortfall of ₹2.00 cr from excluded investors (C)

#### Scenario: Defaults
- **WHEN** a user starts a new call and chooses Investable Capital Percentage, then a second user chooses Percentage of Commitment
- **THEN** the setting is on for the first call and off for the second

#### Scenario: Different close percentages keep their ratio
- **WHEN** a call is 10% for First Close and 5% for Second Close, excludes one investor, and the setting is on
- **THEN** every remaining investor's amount is multiplied by the same factor, so a First Close investor still pays twice the percentage of commitment of a Second Close investor

### Requirement: Cap at undrawn commitment
On calls created after this capability ships, no investor's capital called SHALL exceed their undrawn commitment,
meaning their commitment minus the amounts called from it in other calls, in the commitment's currency. An amount
above it SHALL be lowered to it. With "make up any shortfall" on, the cut SHALL be spread over investors who still
have room, repeating until nobody is over their cap or nobody has room left; anything left SHALL be a shortfall.
With the setting off, the cut SHALL be a shortfall. Calls that existed when the capability shipped SHALL keep
today's amounts, including when recomputed.

#### Scenario: Cap with spread over two passes
- **WHEN** a ₹10 cr Investable Capital Percentage call over A 40%, B 30%, C 20%, D 10% has D with ₹0.55 cr undrawn, C with ₹2.03 cr undrawn, and the setting on
- **THEN** D is called ₹0.55 cr, C ₹2.03 cr, A ₹4.24 cr and B ₹3.18 cr, a total of ₹10.00 cr

#### Scenario: Cap without spread
- **WHEN** the same call has the setting off
- **THEN** D is called ₹0.55 cr, C ₹2.00 cr, A ₹4.00 cr and B ₹3.00 cr, and the call shows a shortfall of ₹0.45 cr from capped investors (D)

#### Scenario: Nobody has room left
- **WHEN** the setting is on and every investor who would receive a spread is already at their undrawn commitment
- **THEN** no investor is called above their undrawn commitment and the remainder is shown as "no investor has undrawn commitment left"

#### Scenario: Existing call keeps today's amounts
- **WHEN** a call created before the capability shipped is recomputed and one investor's amount is above their undrawn commitment
- **THEN** that investor's amount is the same as before the capability shipped

#### Scenario: Ordinary new call unchanged
- **WHEN** a new call has no exclusions and nobody would be above their undrawn commitment
- **THEN** every remittance amount and percentage is the same as it would have been before the capability shipped, and no breakdown is shown

### Requirement: Allocation breakdown
Every remittance whose amount was adjusted (a share of excluded investors, a cap cut or a share of capped investors)
SHALL store and show a breakdown whose lines add up to its capital called: base, share of excluded investors, cap
cut with the undrawn amount, share of capped investors per pass, rounding. The call SHALL show the same breakdown
for every investor, excluded investors marked "Excluded", a totals row and the shortfall split by source, on an
Allocation tab shown only when the call has excluded investors or a cap applied. Each remittance's percentage SHALL
be its own percentage of commitment for Percentage of Commitment calls, and its final amount as a percentage of the
amount to be called for account-entry-based calls. Rounding SHALL make the total equal the target exactly, giving
the difference to the largest investor with room.

#### Scenario: Remittance breakdown adds up
- **WHEN** B's remittance in the 10% call that excludes C, caps D at ₹0.55 cr and has the setting on is opened
- **THEN** it shows "Base: 10% of ₹30.00 cr commitment ₹3.00 cr", "+ Share of excluded investors (C) ₹0.75 cr", "+ Share of capped investors (D) ₹0.30 cr", "= Capital called ₹4.05 cr (13.5% of commitment)"

#### Scenario: Allocation tab
- **WHEN** an approver opens the Allocation tab of that call
- **THEN** it lists A, B, C (Excluded) and D with base, share of excluded, cap cut, share of capped and final, and totals of ₹10.00 cr

#### Scenario: No Allocation tab for an ordinary call
- **WHEN** a call has no exclusions and no cap applied
- **THEN** the call page has no Allocation tab and no remittance shows a breakdown

#### Scenario: Rounding
- **WHEN** a ₹1,000.00 call is shared equally by three investors after an exclusion
- **THEN** the amounts are ₹333.34, ₹333.33 and ₹333.33, totalling ₹1,000.00, and the first shows a ₹0.01 rounding line

### Requirement: Live allocation preview
The new-call form SHALL show a preview of the allocation that updates when the call basis, closes, close
percentages, amount to be called, call date or excluded investors change, without saving the call. The
"make up any shortfall" checkbox SHALL show only when the preview finds a shortfall, with "Total stays ₹X" when on,
or "Total drops to ₹Y. Shortfall ₹Z: …" naming each source when off. A choice the user made by hand SHALL be kept
when the call basis changes. Only users who can create calls in the fund SHALL get a preview.

#### Scenario: Preview updates
- **WHEN** a user picks investor C as excluded on a 10% call
- **THEN** the preview shows C as Excluded and the checkbox with "Total drops to ₹8.00 cr. Shortfall ₹2.00 cr: ₹2.00 cr excluded (C)"

#### Scenario: Hand choice kept
- **WHEN** a user unticks the checkbox on an Investable Capital Percentage call and then switches to Percentage of Commitment and back
- **THEN** the checkbox stays unticked

#### Scenario: Preview refused to outsiders
- **WHEN** a user of another firm, or a user without create rights on the fund, requests a preview directly
- **THEN** the request is refused and no figures are returned
