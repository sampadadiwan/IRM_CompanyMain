## 1. Wizard

- [x] 1.1 Rewrite `capital_distributions/_form.html.erb` as a four-step wizard with Classic Form toggle, one partial for new and edit; keep field names and ids.
- [x] 1.2 Disable distribution basis, sold investments, income, face value for redemption and reinvestment on edit (`_income_and_redemption_fields` `disabled:` local); keep unit prices editable.
- [x] 1.3 Wire `date-change-warning` only on edit.
- [x] 1.4 `new.html.erb` / `edit.html.erb` render the partial directly.
- [x] 1.5 Add the Capital Distribution row to `docs/engineering/wizard_form_patterns.md`.

## 2. Fee cards

- [x] 2.1 `_distribution_fee_fields.html.erb` as a numbered card with Copy To All and Delete in its header, inside `.nested-fields`.
- [x] 2.2 `.distribution-fee*` styles and CSS counter in `scaffolds.scss`, with dark-theme variants; ellipsis and hover title for long fee names.

## 3. Stakeholder New Commitment

- [x] 3.1 Stakeholder New Commitment in `capital_commitments/_index_header.html.erb` lists the commitment form types (like New KYC) and opens the form with the stakeholder, on the first fund the user may create in.
- [x] 3.3 Fund select on the new commitment form (`creatable_funds`), preselected from a fund or else the first one; `commitment_fund_controller.js` reloads the form on change.
- [x] 3.4 `CapitalCommitmentsController#new`/`#create` handle no fund; `CapitalCommitmentPolicy#new_without_fund?`.
- [x] 3.2 Remove the unused `params[:new_commitment]` button from `funds/_fund.html.erb`.

## 4. Cucumber coverage

- [x] 4.1 `features/fund/capital_distribution_wizard.feature`: create through the wizard; income read-only on edit.
- [x] 4.2 `features/fund/investor_tab_new_commitment.feature`: menu lists funds and opens the right form; fund list keeps its button.
- [x] 4.3 Update existing distribution step definitions to start the wizard or use Classic Form.

## 5. Post-deploy steps

- [x] 5.1 Write `post_deploy_steps/capital-distribution-wizard.md` from design.md › Post-deploy steps; run `bin/rails post_deploy:lint` and `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green.
