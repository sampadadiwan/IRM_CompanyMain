namespace :admin do
  resources :validation_rules
  resources :validation_rule_overrides
  resources :support_console_queries, only: %i[index show]
  # add-support-assistant (card ⑧): the read log, super users only
  resources :support_assistant_reads, only: %i[index show]

  namespace :paper_trail do
    resources :versions, except: :index
  end

  namespace :audited do
    resources :audits
  end

  resources :whatsapp_logs
  resources :notifications
  resources :investors
  resources :reports
  resources :quick_links
  resources :quick_link_steps
  resources :users
  resources :entities
  # CKYC 2.0 hosted connections (openspec/changes/archive/2026-12-24-ckyc-2-0-digio, ①)
  resources :ckyc_connections do
    member do
      post :test_connection
      get :certificate
    end
  end
  # A fund's own login at CVL KRA (openspec/changes/archive/2026-12-24-kra-direct-cvl, ①)
  resources :kra_connections do
    member do
      post :test_connection
    end
  end
  resources :documents
  resources :investments
  resources :aggregate_investments
  resources :access_rights
  resources :deals
  resources :deal_investors
  resources :deal_activities
  resources :holdings
  resources :offers
  resources :interests
  resources :folders
  resources :investor_accesses
  resources :secondary_sales
  resources :roles, except: :index
  resources :funding_rounds
  resources :option_pools
  resources :excercises
  resources :funds
  resources :fund_formulas
  resources :valuations
  resources :capital_calls
  resources :capital_commitments
  resources :capital_distributions
  resources :capital_remittances
  resources :capital_remittance_payments
  resources :capital_distribution_payments
  resources :approvals
  resources :approval_responses
  resources :e_signatures

  # namespace :audited do
  #   resources :audits
  # end

  root to: "entities#index"
end
