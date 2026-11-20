# Integrations (openspec/changes/integration-connections): the Integrations page, connection
# actions, and signing in to other systems.
resources :integration_connections, only: %i[index show destroy] do
  member do
    post :pause
    post :resume
  end
end

post "integrations/:provider/connect", to: "integration_oauth#start", as: :integration_connect,
                                       constraints: { provider: /[a-z0-9_]{1,30}/ }
get "integrations/oauth/:provider/callback", to: "integration_oauth#callback", as: :integration_oauth_callback,
                                             constraints: { provider: /[a-z0-9_]{1,30}/ }

