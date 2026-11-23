# QA Checklist: Capital Distribution Wizard

## New distribution
- [ ] New Capital Distribution opens on "1. What to Expect"; steps 2-4 are disabled until reached.
- [ ] Title and date on step 2, income on step 3, fees and status on step 4; Save creates the distribution and its payments.
- [ ] Selecting sold investments on step 3 fills income and face value, as before.
- [ ] Classic Form shows every field on one page; Wizard returns to steps; saving from Classic Form works.

## Edit distribution
- [ ] Step 1 says amounts are for reference.
- [ ] Distribution on, sold investments, income, face value for redemption and reinvestment are read-only; unit prices are editable and save.
- [ ] Changing the distribution date asks for confirmation before saving.

## Fees
- [ ] Each fee is a card headed "Fee 1", "Fee 2", ...; adding and deleting renumbers them.
- [ ] Copy To All copies a fee to every other fee; Delete removes it.
- [ ] A long account entry name is truncated in the select and shows in full on hover once saved.
- [ ] Cards are readable in dark theme.

## Stakeholder New Commitment
- [ ] On a stakeholder's Commitments tab, New Commitment lists the funds the user can update.
- [ ] Choosing a fund opens the commitment form with that fund and stakeholder selected.
- [ ] With multiple commitment form types, each fund appears once per form type.
- [ ] A fund's own Commitments list still has its single New Commitment button.
- [ ] Investor users don't see the menu.
