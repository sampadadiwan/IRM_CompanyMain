# Capital Distribution Form as a Guided Wizard

## Why

The capital distribution form was one long single page. It held distribution details, the basis,
sold investments, income, redemption, reinvestment, unit prices, fees and status. Users could not
easily tell what was required, or which amounts drive the generated payments. Capital Call and
Custom Notification already use the shared wizard pattern (`docs/engineering/wizard_form_patterns.md`),
so the distribution form was the odd one out.

On a stakeholder's page, the Commitments tab had no way to start a new commitment, because it has
no fund in context.

## What Changes

- **New and edit Capital Distribution share one four-step wizard.** The steps are
  1. What to Expect, 2. Distribution Details, 3. Amounts & Unit Prices, 4. Fees & Status.
  A **Classic Form** toggle shows every step on one page.
- **On edit, the amounts that payments were computed from are read-only.** These are
  distribution basis, sold investments, income, face value for redemption and reinvestment. Unit
  prices stay editable. The distribution-date-change confirmation is wired in only on edit.
- **Field names and ids are unchanged**, so the existing `capital-distribution`,
  `add-pis-to-capital-distribution`, `call-copy` and `distribution-fee-fields` Stimulus
  controllers keep working.
- **Each distribution fee is a numbered card** ("Fee 1", "Fee 2", ...) with Delete in its header;
  the first fee's header also has Copy To All (unchanged: it copies the first fee to the rest). A long fee name is truncated with an ellipsis, and the full name shows on hover.
- **New Commitment from a stakeholder's Commitments tab.** Like New KYC, it lists the commitment
  form types (a single button when there is one). It opens the commitment form with the stakeholder
  selected, on the first fund the user may create in. The new commitment form now has a **Fund
  select** to switch fund; opened from a fund, that fund is selected. Choosing a fund reloads the form for it. The old hidden
  `params[:new_commitment]` button on the fund card is removed.

## Capabilities

### New Capabilities
- `funds/capital-distribution-wizard`: the steps, edit-mode locks and fee layout of the capital
  distribution form.
- `funds/stakeholder-new-commitment`: starting a commitment from a stakeholder's Commitments tab.

### Modified Capabilities

(none — `funds/capital-distribution-journey` covers the journey around the form, not its layout)

## Impact

- **Views:** `capital_distributions/_form.html.erb` (rewritten as a wizard), `new.html.erb`,
  `edit.html.erb`, `_income_and_redemption_fields.html.erb` (`disabled:` local),
  `_distribution_fee_fields.html.erb` (card layout); `capital_commitments/_index_header.html.erb`,
  `capital_commitments/_form.html.erb` (Fund select; fund-dependent fields only once a fund is
  chosen), `funds/_fund.html.erb`.
- **JS:** new `app/javascript/controllers/commitment_fund_controller.js`.
- **Controller / policy:** `CapitalCommitmentsController#new` and `#create` handle a commitment with
  no fund; `CapitalCommitmentPolicy#new_without_fund?` and `#creatable_funds`.
- **Styles:** `app/assets/stylesheets/custom/scaffolds.scss` (`.distribution-fee*`).
- **Docs:** `docs/engineering/wizard_form_patterns.md` lists the fourth wizard.
- **Tests:** Cucumber `features/fund/capital_distribution_wizard.feature`,
  `features/fund/investor_tab_new_commitment.feature`. Existing distribution step definitions
  now start the wizard or switch to Classic Form before filling fields.
- **No model or migration changes.**
