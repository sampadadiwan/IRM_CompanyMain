# Agent Outbox (openspec/changes/add-jarvis-outbox, lld.md > Controllers): what AI agents drafted for investors, waiting for a
# person; the approval proposals that confirm them; and the passkeys that confirm with a fingerprint or face.
resources :agent_outbox_messages, only: %i[index show edit update] do
  member do
    get :preview
    patch :hold
    patch :release
    patch :discard
  end
  collection do
    match "bulk", action: :bulk, via: %i[patch post]
  end
end

resources :agent_outbox_approvals, only: %i[create show] do
  member do
    get :options
    post :send_code
    post :confirm
  end
end

resources :passkeys, only: %i[index new create destroy]
