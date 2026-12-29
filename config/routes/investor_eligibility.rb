# US SPV investor eligibility — openspec/changes/us-spv-investor-onboarding/design.md
scope "investor_kycs/:investor_kyc_id", as: :investor_kyc do
  resources :eligibility_declarations, only: %i[new create] do
    member do
      # The exact words the investor read, with the answers
      get :wording
      patch :accept
      patch :reject
    end
  end
  resources :investor_tax_forms, only: %i[new create]
  # The acknowledgement checkboxes of one SPV
  get "spvs/:fund_id/statements", to: "spv_acknowledgements#show", as: :spv_statements
  post "spvs/:fund_id/statements", to: "spv_acknowledgements#create"
end

# Each record's own address: its document's page links to its owner
get "investor_eligibility_declarations/:id", to: "eligibility_declarations#show", as: :investor_eligibility_declaration
get "investor_tax_forms/:id", to: "investor_tax_forms#show", as: :investor_tax_form

# The Members eligibility tab of a US SPV
get "funds/:fund_id/spv_members", to: "spv_members#index", as: :fund_spv_members
