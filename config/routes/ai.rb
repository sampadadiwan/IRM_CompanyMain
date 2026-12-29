resources :faq_threads do
  post :create_message, on: :member
end

resources :support_agents do
  collection do
    post  'run'
    post  'setup'
    get   'llm_keys'
    patch 'llm_keys', action: 'update_llm_keys'
    get   'note_summaries'
    patch 'update_score'
    patch 'update_note_summary'
    get   'deal_steps'
  end
  member do
    post 'run_with_steps'
    post 'run_batch'
    post 'cancel'
    get 'status'
    get 'step_details'
    get 'deal_steps'
    get 'kyc_run_output'
    # What one run produced (Execution History row, loaded when opened)
    get 'execution_logs/:log_id/report', action: :execution_report, as: :execution_report
  end

  # Agent Schedule routes
  resource :agent_schedule, only: %i[show create update destroy] do
    get :executions, on: :collection
    get 'executions/:execution_id', action: :execution, as: :execution, on: :collection
  end

  # whatsapp-assistant-trust card ⑥ — the LP Assistant's WhatsApp conversations (read-only)
  resources :whatsapp_conversations, only: %i[index show]

  # Generic chat routes — the floating chat window (support_agents/_chat_panel) on the chat kit
  resources :chats, controller: 'support_agent_chats', only: %i[index create destroy] do
    member do
      patch :feedback, controller: 'support_agent_chat_feedbacks', action: :update
      # H47 — one Support Assistant conversation as a PDF (its owner only, X75)
      get :transcript, controller: 'support_assistant_transcripts', action: :show
    end
  end
end

# CS Feedback Review Dashboard — Super Admin queue for flagged responses + escalations
resources :cs_feedback_reviews, only: %i[index show update] do
  member do
    post :retest
  end
end

resources :customer_support_escalations, only: %i[show update]

# FAQ Manager — support-managed user-guide FAQs and chatbot guide search (docs/modules/ai/customer_support_agent/guide_faq_search_prd.md)
resources :faq_entries do
  member do
    patch :publish
    patch :archive
    patch :verify
  end
  collection do
    post :import
  end
end
resources :guide_search_synonyms, except: %i[show]
resources :guide_search_misses, only: %i[index]
# All FAQs from every user guide on one page, for anyone who can read the guides
get 'faqs', to: 'faqs#index', as: :faqs

resources :agent_charts do
  post 'regenerate', on: :member
end
resource :portfolio_company_dashboard, only: [:show], controller: "portfolio_company_dashboard" do
  post :send_reminders
  post :run_validation
end

# Portfolio Scoring Dashboard — buckets portfolio companies by grade tier
resource :portfolio_scoring_dashboard, only: [:show], controller: "portfolio_scoring_dashboard" do
  post :run_scoring
end

# Presentation Analyst Dashboard — buckets portfolio companies by Management
# Accountability tier, aggregates cross-period flags and the pre-board
# briefing across the portfolio.
resource :presentation_analyst_dashboard, only: [:show], controller: "presentation_analyst_dashboard" do
  post :run_analysis
end

resources :ai_checks do
  post 'run_checks', on: :collection
  get 'run_checks', on: :collection
end
resources :chats do
  post :send_message, on: :member
end
resources :ai_rules

# AI Portfolio Report Builder
resources :ai_portfolio_reports do
  collection do
    post :create_from_folder
    get  :evaluation_folder_documents
    post :upload_evaluation_documents
  end

  member do
    get :collated_report           # View the collated report page
    patch :save_collated_report    # Save edits to collated report
    get :export_pdf                # Export as PDF
    get :export_docx               # Export as Word
    patch :toggle_master_web_search
  end

  resources :ai_report_sections do
    member do
      post :add_content
      post :regenerate
      patch :toggle_web_search
      post :toggle_reviewed
      post :generate_chart_preview
      post :insert_chart
      post :remove_chart
    end
  end
end

resources :investment_criteria_templates do
  member do
    get :preview # For AJAX preview in report creation form
  end
end

resources :assistants, only: [:show] do
  collection do
    post :ask
    post :transcribe
    get :generate_slides
    get :efficiency_report
  end
end

resources :assistant_tasks

post    '/mcp', to: 'mcp#create'
get     '/mcp', to: 'mcp#create'    # SSE endpoint for server-initiated messages (MCP Streamable HTTP)
options '/mcp', to: 'mcp#preflight' # CORS preflight

# Support Console — :support users ask Claude Code about one mapped client (support-console change)
get 'support_console', to: 'support_console#index', as: :support_console
get 'support_console/machine', to: 'support_console#machine_status', as: :support_console_machine_status
post 'support_console/machine/:machine_action', to: 'support_console#machine', as: :support_console_machine,
                                                constraints: { machine_action: /start|stop/ }
get 'support_console/:entity_id', to: 'support_console#show', as: :support_console_entity
post 'support_console/:entity_id/turns', to: 'support_console#create_turn', as: :support_console_turns
delete 'support_console/:entity_id/turns/current', to: 'support_console#stop_turn', as: :support_console_stop_turn

# Jarvis voice spike (openspec/changes/add-jarvis-voice-spike): start, reconnect and end a voice session. Tool calls
# (phase 2) and turn reports (phase 3) go under it.
# add-jarvis-wow card ⑧: full-screen Jarvis for firms CapHive has allowed on stage
get 'jarvis/stage', to: 'jarvis_stage#show', as: :jarvis_stage

resources :jarvis_sessions, only: %i[create destroy] do
  post :reconnect, on: :member
  patch :page_scope, on: :member
  patch :page, on: :member
  resources :tool_calls, only: :create, controller: "jarvis_tool_calls"
  resources :turns, only: :create, controller: "jarvis_turns"
  # add-jarvis-slow-brain: the server sorts each question into A / B / C and, for C, offers a deep dive
  resources :routes, only: :create, controller: "jarvis_routes"
end

# Deep dive (add-jarvis-slow-brain, owner decision 2026-12-18): approve or decline the offer, cancel the run. Own records only.
resources :jarvis_deep_offers, only: [] do
  member do
    post :approve
    post :decline
  end
end
# index = Ready answers, show = one answer's card, delivered (PATCH, never a GET) = the user has seen it (add-jarvis-slow-brain ⑧)
resources :jarvis_deep_runs, only: %i[index show] do
  post :cancel, on: :member
  patch :delivered, on: :member
end

# Jarvis Console (openspec/changes/add-jarvis-console): the firm's house rules, one record per firm, so no id in the URL (X113).
resource :jarvis_house_rules, only: %i[edit update] do
  # Review templates (owner, Dec 19, 2026): Check reads the firm's text with one model call and shows what it understood; Apply and
  # Reset store or remove one review kind's template. Same firm-only record and policy as the rules (no id in the URL).
  post :check_review_template
  patch :apply_review_template
  patch :reset_review_template
end

# Jarvis briefing card (add-jarvis-wow card ③): the panel fetches it when it opens; Dismiss marks it heard. No id: always the signed-in user's own.
get 'jarvis_briefing', to: 'jarvis_briefings#show', as: :jarvis_briefing
post 'jarvis_briefing/dismiss', to: 'jarvis_briefings#dismiss', as: :dismiss_jarvis_briefing

# Jarvis "How to use" guide: example questions on the user's own records, fetched when first opened
get 'jarvis_how_to', to: 'jarvis_how_tos#show', as: :jarvis_how_to

# Jarvis IC decks (add-jarvis-wow, card ⑦): the owner's slides, title edits, review. Only the builder may open one (JarvisDeckPolicy).
resources :jarvis_decks, only: %i[show update destroy] do
  post :review, on: :member
end

# Jarvis activity (add-jarvis-console, card ⑧): the turns Jarvis recorded, read by a company admin (the firm's) or a GP user (their own)
resources :jarvis_turns, only: %i[index show]
