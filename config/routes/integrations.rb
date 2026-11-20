# Integrations (openspec/changes/integration-connections): the Integrations page, connection
# actions, and signing in to other systems.
resources :integration_connections, only: %i[index show destroy] do
  member do
    post :pause
    post :resume
    post :test_message
  end
end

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

# Simulated sign-in (integration-simulated-systems D4): CapHive's copy of the vendor's consent page
get "integration_simulators/consent/:provider", to: "integration_simulated_consent#show", as: :integration_simulated_consent,
                                                constraints: { provider: /[a-z0-9_]{1,30}/ }
post "integration_simulators/consent/:provider", to: "integration_simulated_consent#create",
                                                 constraints: { provider: /[a-z0-9_]{1,30}/ }
