# US SPV filings — openspec/changes/us-spv-filings/design.md#-screens-and-reminders
resources :spv_filings, only: %i[index show] do
  member do
    # GETs draw a form in a modal
    get :evidence, action: :new_evidence
    post :evidence
    get :not_required, action: :new_not_required
    patch :not_required
    post :verify
  end
end

# The Filings tab of one SPV and its first sale
scope "funds/:fund_id" do
  resource :spv_offering, only: %i[show edit update], as: :fund_spv_offering do
    get :first_sale, action: :new_first_sale
    patch :first_sale
    get :close, action: :new_close
    patch :close
    post :refresh
  end
end

# No edit or destroy: a change is a new version
resources :us_state_filing_rules, only: %i[index new create] do
  patch :review, on: :member
end
