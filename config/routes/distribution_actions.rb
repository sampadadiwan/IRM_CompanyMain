# Confirming a change to a capital distribution that Jarvis proposed (docs/modules/ai/jarvis/jarvis_distribution_management_design.md).
# No create: only Jarvis's tools write a proposal.
resources :distribution_action_proposals, only: %i[show] do
  member do
    get :options
    post :confirm
  end
end
