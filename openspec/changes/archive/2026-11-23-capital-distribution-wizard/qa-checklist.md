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
- [ ] On a stakeholder's Commitments tab, New Commitment lists the commitment form types (single button with one).
- [ ] It opens the commitment form with the stakeholder selected, on the first fund (by name) the user may create in.
- [ ] The Fund select lists the funds the user may create commitments in; choosing one reloads the form for it with the stakeholder kept.
- [ ] From a fund, New Commitment opens the form with that fund selected; switching funds reloads the form.
- [ ] Editing a commitment does not show the Fund select.
- [ ] A non-admin employee with commitment access to one fund only sees that fund.
- [ ] A fund's own Commitments list still has its single New Commitment button.
- [ ] Investor users don't see the menu.
