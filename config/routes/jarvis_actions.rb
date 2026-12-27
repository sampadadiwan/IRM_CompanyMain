# Plans Jarvis prepared (docs/modules/ai/jarvis/jarvis_actions_design.md): read, corrected, approved and stopped by the person who asked.
# No create: only Jarvis's tools write a plan.
resources :jarvis_plans, only: %i[index show] do
  member do
    get :confirm
    post :challenge
    post :approve
    get :confirm_stop
    post :stop
    post :dismiss
    post :finish
  end
  # By number, within the plan: a changed plan has new step rows
  resources :steps, only: %i[edit update destroy], controller: "jarvis_plan_steps", param: :position
end
