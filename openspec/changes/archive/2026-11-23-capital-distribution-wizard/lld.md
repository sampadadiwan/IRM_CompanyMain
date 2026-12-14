# LLD: Capital Distribution Wizard

## Files

| File | Change |
|---|---|
| `capital_distributions/_form.html.erb` | Wizard container (`wizard form-mode tooltip`, plus `date-change-warning` on edit); mode toggle; `stepwizard` header with 4 steps; panels `#step-1`..`#step-4` |
| `capital_distributions/new.html.erb`, `edit.html.erb` | Render the partial directly (the wizard owns its column layout) |
| `capital_distributions/_income_and_redemption_fields.html.erb` | `disabled:` local applied to income and face value for redemption |
| `capital_distributions/_distribution_fee_fields.html.erb` | `.nested-fields.distribution-fee` card: header (title, Copy To All, Delete) and body (name/fee type row, dates/amount row) |
| `app/assets/stylesheets/custom/scaffolds.scss` | `#form_distribution_fee` counter; `.distribution-fee`, `__header`, `__title::after`, `__body`, `__name`; dark-theme variants |
| `capital_commitments/_index_header.html.erb` | Stakeholder New Commitment: form types menu (or single button), links without a fund |
| `capital_commitments/_form.html.erb` | Fund select on new (`creatable_funds`, `commitment-fund` controller), always with a fund selected |
| `app/javascript/controllers/commitment_fund_controller.js` | On Fund change, reload `new_capital_commitment_path` with fund, investor and form type |
| `capital_commitments_controller.rb`, `capital_commitment_policy.rb` | `new` without a fund: `new_without_fund?`, then the first of `creatable_funds`; fund-less `create` redirects back |
| `funds/_fund.html.erb` | Remove the `params[:new_commitment]` button |
| `docs/engineering/wizard_form_patterns.md` | Add Capital Distribution row |

## Step contents

1. **What to Expect.** Explains create vs edit, and on edit states that amounts are for reference.
2. **Distribution Details.** Fund picker (replicated distribution only), title, distribution date
   (`date_change_warning_target: "input"`), notes.
3. **Amounts & Unit Prices.** Distribution on, sold investments, income/redemption partial,
   reinvestment, unit prices (`#price-container`, `call-copy`). Everything except unit prices is
   `disabled: editing`.
4. **Fees & Status.** Fee cards (cocoon), completed and send-notification toggles, Back / Save.

## Tests

- `features/fund/capital_distribution_wizard.feature` with `capital_distribution_wizard_steps.rb`.
- `features/fund/investor_tab_new_commitment.feature` with `investor_tab_new_commitment_steps.rb`.
- `capital_distribution.rb`, `capital_distribution_journey_steps.rb` and
  `distribution_fee_copy_to_all_steps.rb` now switch to Classic Form before filling fields.
