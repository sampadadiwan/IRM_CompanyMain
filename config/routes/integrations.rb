# Integrations (openspec/changes/integration-connections): the Integrations page, connection
# actions, and signing in to other systems.
resources :integration_connections, only: %i[index show update destroy] do
  # integration-entitlements H2 — ask CapHive to enable a connector that is off for the firm
  post :request_enable, on: :collection
  # salesforce-connector ② ⑦ — matches (investor ↔ account) and the review list
  resources :matches, controller: "integration_matches", only: %i[index destroy] do
    collection do
      post :suggest
      post :confirm
      post :search
      post :pick
      post :check_object
    end
  end
  # integration-field-mapping ⑧ — which object and fields CapHive's figures go to
  resources :field_mappings, controller: "integration_field_mappings", only: %i[index] do
    collection do
      post :describe
      post :save
      post :save_keys
      post :save_inbound
      post :reset
    end
  end
  # xero-connector ⑤ — accounts → KPIs
  resources :account_mappings, controller: "integration_account_mappings", only: %i[index update] do
    collection do
      post :suggest
      post :confirm
      post :standard_kpis
      # xero-fund-ledger-sync ③ — the clearing accounts of a fund's Xero
      post :clearing
      # integration-portfolio-scale H1
      post :copy
    end
  end
  # document-storage-sync ② — the Storage tab: the folder CapHive copies into and the kinds it copies
  resource :storage, controller: "integration_document_storage", only: %i[show] do
    get :browse
    post :root
    patch :kinds
  end
  resources :review_items, controller: "integration_review_items", only: %i[index] do
    member do
      get :accept_form
      post :accept
      post :dismiss
    end
  end
  member do
    post :pause
    post :resume
    post :test_message
    get :activity
    get :events
    patch :investor_details
    patch :capture
    get :capture_tab
    # xero-fund-ledger-sync H5
    get :reconcile
    # salesforce-two-way-sync E3
    patch :correct_edits
    # integration-usability H1, H2
    post :retry_run
    post :retry_failed
    # webhook-out-v2 H2
    post :replay
    # integration-instant-sync H1, H3, E4
    get :push_tab
    post :push_enable
    delete :push_disable
    post :sync_now
    post :send_all
  end
end

# xero-connector ① ② — connect links (a founder's pages are public; the link is the credential)
resources :integration_connect_links, only: %i[create]
get "integrations/connect/choose/:id", to: "integration_connect_links#choose", as: :connect_link_choose
post "integrations/connect/choose/:id", to: "integration_connect_links#chosen", as: :connect_link_chosen
get "integrations/connect/:provider/callback", to: "integration_connect_links#callback", as: :connect_link_callback,
                                               constraints: { provider: /[a-z0-9_]{1,30}/ }
get "integrations/connect/:token", to: "integration_connect_links#show", as: :connect_link, constraints: { token: /[A-Za-z0-9_-]{20,100}/ }
post "integrations/connect/:token", to: "integration_connect_links#start", as: :connect_link_start, constraints: { token: /[A-Za-z0-9_-]{20,100}/ }
get "integrations/connect/:token/simulated", to: "integration_connect_links#simulated_consent", as: :simulated_connect_link_consent,
                                             constraints: { token: /[A-Za-z0-9_-]{20,100}/ }
post "integrations/connect/:token/simulated", to: "integration_connect_links#simulated_allow", as: :simulated_connect_link_allow,
                                              constraints: { token: /[A-Za-z0-9_-]{20,100}/ }
resources :integration_organisation_choices, only: %i[show create], path: "integrations/organisation"

# integration-instant-sync — the other system says "sync now" (no session; the push token is the credential)
post "integrations/push/:id", to: "integration_push#create", as: :integration_push, constraints: { id: /\d{1,20}/ }

# accounting-connectors ④ — Tally: connected by naming the company in Tally; the books arrive as Tally's uploaded export
# plaid-bank-feed ① — a fund's bank feed: Link token, the simulated Link page, connect / reconnect; ③ Plaid's signed messages
post "integrations/plaid/link_token", to: "plaid_connections#link_token", as: :plaid_link_token
get "integrations/plaid/simulated_link", to: "plaid_connections#simulated_link", as: :plaid_simulated_link
post "integrations/plaid", to: "plaid_connections#create", as: :plaid_connections
post "integrations/plaid/webhook", to: "plaid_webhooks#create", as: :plaid_webhook

# granola-notes-sync ① — Granola: connected by pasting an API key; edit / update reconnect with a new one
# granola-notes-sync ⑥ — the meetings read from Granola: the page, and the Meetings tab of a connection
resources :granola_meetings, only: %i[index], path: "integrations/granola/meetings" do
  post :rematch_all, on: :collection
  member do
    get :file_form
    post :file
    post :discard
    post :rematch
  end
end
resources :granola_connections, only: %i[new create edit update], path: "integrations/granola", constraints: { id: /\d+/ }

resources :tally_connections, only: :create, path: "integrations/tally" do
  member do
    post :upload
    get :sample
  end
end
post "integrations/connect/:token/upload", to: "integration_connect_links#upload", as: :connect_link_upload,
                                           constraints: { token: /[A-Za-z0-9_-]{20,100}/ }

# slack-firm-owned-app ① — the firm's own Slack app: its description, keys and channels
resource :slack_app, only: %i[show update destroy], path: "integrations/slack/app" do
  get :manifest
end

# slack-capture D1 — signed requests from another system (no session)
post "integrations/inbound/:provider", to: "integration_inbound#create", as: :integration_inbound,
                                       constraints: { provider: /[a-z0-9_]{1,30}/ }
# slack-firm-owned-app D3 — the same, at a firm's own address (the token names the firm; its own secret signs)
post "integrations/inbound/:provider/:token", to: "integration_inbound#create", as: :integration_inbound_firm,
                                              constraints: { provider: /[a-z0-9_]{1,30}/, token: /[A-Za-z0-9_-]{20,100}/ }

post "integrations/:provider/connect", to: "integration_oauth#start", as: :integration_connect,
                                       constraints: { provider: /[a-z0-9_]{1,30}/ }
get "integrations/oauth/:provider/callback", to: "integration_oauth#callback", as: :integration_oauth_callback,
                                             constraints: { provider: /[a-z0-9_]{1,30}/ }

# Simulators page (design D17): CapHive staff run any connector's simulator for an entity.
resources :integration_simulators, only: :index do
  collection do
    get "tab/:provider", action: :tab, as: :tab, constraints: { provider: /[a-z0-9_]{1,30}/ }
    post :connect
    post :fail, action: :simulate_failure
    post :recover
    post :remove
  end
end

# Showcase scenarios (integration-showcase): prepare, step, run all, reset
scope "integration_simulators" do
  resources :integration_showcase_scenarios, path: "scenarios", only: :index, param: :key do
    post :prepare, on: :collection
    member do
      post :step
      post :run_all
      post :reset
    end
  end
end

# Simulator console of one simulated connection (integration-simulated-systems card ⑧)
scope "integration_simulators/connections/:connection_id/console", controller: "integration_simulator_console",
                                                                   constraints: { connection_id: /\d+/ } do
  get "/", action: :show, as: :integration_simulator_console
  get "records", action: :records, as: :integration_simulator_console_records
  post "records", action: :create_record
  patch "records/:record_id", action: :update_record, as: :integration_simulator_console_record
  delete "records/:record_id", action: :destroy_record
  get "api_calls", action: :api_calls, as: :integration_simulator_console_api_calls
  get "faults", action: :faults, as: :integration_simulator_console_faults
  post "fault", action: :set_fault, as: :integration_simulator_console_fault
  delete "fault", action: :clear_fault
  post "reset", action: :reset, as: :integration_simulator_console_reset
end

# Simulated Slack's capture tools in the console (integration-showcase M1)
scope "integration_simulators/connections/:connection_id/slack", controller: "slack_simulator_capture",
                                                                 constraints: { connection_id: /\d+/ } do
  post "shortcut", action: :shortcut, as: :slack_simulator_shortcut
  post "command", action: :command, as: :slack_simulator_command
  post "forms/:view_id/submit", action: :submit, as: :slack_simulator_submit
  get "forms/:view_id/options", action: :options, as: :slack_simulator_options
end

# Simulated Salesforce's console tools (salesforce-connector H14)
post "integration_simulators/connections/:connection_id/salesforce/opportunities/won",
     to: "salesforce_simulator#mark_won", as: :salesforce_simulator_mark_won, constraints: { connection_id: /\d+/ }

# Simulated HubSpot / Dynamics 365 console: mark a deal won (crm-connectors-hubspot-dynamics HS H14, DY H15)
post "integration_simulators/connections/:connection_id/crm/won",
     to: "integration_crm_simulator#mark_won", as: :integration_crm_simulator_mark_won, constraints: { connection_id: /\d+/ }

# integration-portfolio-scale § 2 — connect links to many portfolio companies
get "integrations/portfolio", to: "integration_portfolio_links#index", as: :integration_portfolio_links
post "integrations/portfolio", to: "integration_portfolio_links#create"

# integration-health-console — connections that need attention across firms (CapHive staff)
get "integrations/health", to: "integration_health#index", as: :integration_health

# integration-entitlements H4 — about one integration (listed whether or not it is enabled for the firm)
get "integrations/systems/:key", to: "integration_systems#show", as: :integration_system, constraints: { key: /[a-z0-9_]{1,30}/ }

# Webhook endpoints (integration-webhook-out D2): added by a form; the secret page shows it once
resources :integration_webhooks, only: %i[new create], path: "integrations/webhooks" do
  member do
    get :secret
    post :rotate
    post :reconnect
  end
end

# Simulated sign-in (integration-simulated-systems D4): CapHive's copy of the vendor's consent page
get "integration_simulators/consent/:provider", to: "integration_simulated_consent#show", as: :integration_simulated_consent,
                                                constraints: { provider: /[a-z0-9_]{1,30}/ }
post "integration_simulators/consent/:provider", to: "integration_simulated_consent#create",
                                                 constraints: { provider: /[a-z0-9_]{1,30}/ }
