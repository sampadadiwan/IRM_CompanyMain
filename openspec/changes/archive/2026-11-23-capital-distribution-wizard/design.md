# Design: Capital Distribution Wizard

## Context

`docs/engineering/wizard_form_patterns.md` describes the shared wizard: a generic `wizard` Stimulus
controller, a `form-mode` controller for the Classic Form toggle, and `.setup-content` step panels.
The Capital Call form is the closest model: one partial for new and edit, no Review step, and a
date-change warning only on edit.

## Decisions

1. **Model on Capital Call, not Custom Notification.** There is no Review & Save step, and the last
   step ends with Back/Save. The doc recommends skipping the review step by default.
2. **One partial, gated by `editing = capital_distribution.persisted?`.** The container adds the
   `date-change-warning` controller and the form's `submit->date-change-warning#interceptSubmit`
   action only when editing.
3. **Keep every field name and id.** The existing controllers look fields up by id
   (`#distribution_fee_fee_name`, the price container, and others), so the markup moves into step
   panels without being renamed. This keeps the JS untouched.
4. **Disable amounts on edit rather than hide them.** Disabled inputs are not submitted, as on the
   old form, so payments cannot be silently recomputed. Showing them read-only keeps them visible
   for reference. `_income_and_redemption_fields` takes a `disabled:` local.
5. **Number fee cards with a CSS counter.** `#form_distribution_fee` resets the counter and each
   `.distribution-fee` increments it. Cocoon hides a deleted saved row with `display: none`, and
   hidden rows are not counted, so the numbers stay right without JS. Copy To All and Delete stay
   inside `.nested-fields`, because cocoon and `distribution-fee-fields` find the fee through it.
6. **Stakeholder New Commitment as a dropdown in `_index_header`.** It is shown only when
   `fund.nil? && params[:investor_id]` and the user is not in an investor role. Funds are filtered
   with `policy(f).update?`, the same check that gates the fund-level button. Each link passes
   `capital_commitment[fund_id]`, `[investor_id]` and `[form_type_id]`, which the commitment form
   already reads. The unused `params[:new_commitment]` button on `funds/_fund` is removed.

## Post-deploy steps

- `staging_in` · `qa-checklist`: run `qa-checklist.md` on staging and record the sign-off.
- No migrations, flags or rake tasks.

## Risks

- Cucumber steps that filled the old single page now need to start the wizard or switch to Classic
  Form first. The existing distribution steps were updated for this.
- The fund filter in the dropdown runs a policy check per fund. Entities have few funds, so this
  is acceptable.
