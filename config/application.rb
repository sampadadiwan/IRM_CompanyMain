require_relative "boot"

require "rails/all"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)
Dotenv::Rails.load
# Which region's document buckets and email this server uses. Decided here so that a server which
# cannot tell stops before it serves anyone; a deploy boots the app first, so it fails before going live.
require_relative "../lib/document_store"
require_relative "../lib/email_service"
DocumentStore.current
EmailService.current

module CapHive
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 7.0

    # YJIT: ~20-37% less controller time on the funds list views. Only takes effect if Ruby was
    # compiled with rustc available — bin/setup-yjit does that on a dev machine,
    # `cap <stage> yjit:enable` on a server; config/initializers/yjit_check.rb warns otherwise.
    # On in every env: dev and test (long-lived cucumber workers benefit), staging and production
    # (IN and US). Keep in step with YJIT_STAGES in lib/capistrano/tasks/yjit.rake, which builds
    # the YJIT Ruby and jemalloc preload on those servers.
    # YJIT=0 opts out, e.g. to bisect a suspected YJIT issue on plain Ruby.
    config.yjit = ENV["YJIT"] != "0"

    config.active_support.key_generator_hash_digest_class = OpenSSL::Digest::SHA1

    # lib/middleware holds top-level Rack middleware loaded via require_relative from
    # initializers, and lib/rubocop holds custom cops loaded only by RuboCop; neither
    # follows Zeitwerk naming, so autoloading them breaks eager_load!.
    config.autoload_lib(ignore: %w[assets middleware rubocop tasks])

    # Exclude subdirectories within controllers/, dashboards/, and policies/ from being Zeitwerk
    # roots — they are namespaces (e.g. Admin::, Audited::, Noticed::) resolved relative to
    # their parent dir. Also exclude delivery_methods/ itself (namespace dir at pack level).
    # concerns/ dirs are the exception: they define flat top-level constants, so re-added below.
    config.autoload_paths += Rails.root.glob('app/packs/**/').reject do |path|
      path_str = path.to_s
      path_str.match?(%r{/(controllers|channels|dashboards|policies)/[^/]+}) ||
        path_str.match?(%r{/(delivery_methods|account_entry_allocation)/?$}) ||
        # nested namespaces inside the allocation engine, e.g. IncrementalMigration::Plan
        path_str.include?("/account_entry_allocation/") ||
        # workflow_checks/ is a namespace (WorkflowChecks::Registry, WorkflowChecks::CapitalCall::*)
        # spread across packs, not a root of flat constants
        path_str.match?(%r{/workflow_checks(/|$)}) ||
        # doc_checks/ folders are the DocChecks:: namespace (DocChecks::Registry, DocChecks::Kyc,
        # DocChecks::RunJob), spread across the documents and investor_kycs packs
        path_str.match?(%r{/doc_checks(/|$)}) ||
        # ckyc/ folders are the Ckyc:: namespace (Ckyc::Client, Ckyc::Record, Ckyc::Submit) in the
        # investor_kycs pack - openspec/changes/archive/2026-12-24-ckyc-2-0-digio
        path_str.match?(%r{/ckyc(/|$)}) ||
        # kra/ folders are the Kra:: namespace (Kra::Cvl::Gateway) in the investor_kycs pack
        # - openspec/changes/archive/2026-12-24-kra-direct-cvl
        path_str.match?(%r{/kra(/|$)}) ||
        # allocation_review/ is the AllocationReview:: namespace (AllocationReview::Diagnosis) in the funds pack
        path_str.match?(%r{/allocation_review(/|$)}) ||
        # call_review/ is the CallReview:: namespace (CallReview::Diagnosis) in the capital_calls pack
        path_str.match?(%r{/call_review(/|$)}) ||
        # distribution_review/ is the DistributionReview:: namespace (DistributionReview::Diagnosis) in the capital_distributions pack
        path_str.match?(%r{/distribution_review(/|$)}) ||
        # ratio_review/ is the RatioReview:: namespace (RatioReview::RatioFinder) in the funds pack
        path_str.match?(%r{/ratio_review(/|$)}) ||
        # jarvis_gold/ is the JarvisGold:: namespace (JarvisGold::Item, ::Scorer) in the jarvis pack - openspec/changes/add-jarvis-slow-brain
        path_str.match?(%r{/jarvis_gold(/|$)}) ||
        # jarvis_review_pack/ is the JarvisReviewPack:: namespace (JarvisReviewPack::CapitalCall) in the jarvis pack - docs/modules/ai/jarvis/jarvis_reviews_design.md
        path_str.match?(%r{/jarvis_review_pack(/|$)}) ||
        # jarvis_brief/ is the JarvisBrief:: namespace (JarvisBrief::OverdueCalls, ::Context) in the jarvis pack - docs/modules/ai/jarvis/jarvis_brief_me_design.md
        path_str.match?(%r{/jarvis_brief(/|$)}) ||
        # loan_credit_effects/ is the LoanCreditEffects:: namespace (LoanCreditEffects::WriteOff) in the debt pack - openspec/changes/debt-fund-management
        path_str.match?(%r{/loan_credit_effects(/|$)})
    end.map(&:to_s)
    config.autoload_paths += Rails.root.glob('app/packs/**/controllers/concerns/').map(&:to_s)
    # Strings, not Pathnames: view_component >= 4.17 hands autoload_paths to
    # ActiveSupport::FileUpdateChecker, which calls String#gsub on each entry.
    config.autoload_paths << Rails.root.join('lib').to_s

    # LP mobile app web review build (Expo web) — CORS for one local origin, never in production.
    # See lib/middleware/mobile_web_cors.rb.
    if ENV["MOBILE_WEB_ORIGIN"].present? && !Rails.env.production?
      require_relative "../lib/middleware/mobile_web_cors"
      config.middleware.insert_before 0, MobileWebCors, ENV.fetch("MOBILE_WEB_ORIGIN", nil)
    end

    # Changed: Added nda_configs to core view paths.
    # Why: New NdaConfig pack needs its views directory registered for template resolution.
    core_view_paths = %w[access_rights documents entities folders notes permissions reminders tasks users investors investor_accesses valuations nudges base investor_kycs fees signature_workflows kyc_datas notifications core support_client_mappings validation_rules workflow_templates email_deliverability nda_configs mobile security_events quick_capture investor_eligibility]

    core_view_paths.each do |view_path|
      config.paths['app/views'].unshift("#{Rails.root}/app/packs/core/#{view_path}/views")
      config.paths['app/helpers'].unshift("#{Rails.root}/app/packs/core/#{view_path}/helpers")
    end

    misc_view_paths = %w[approvals form_types form_custom_fields payments investor_notices import_uploads esigns kanbans grid_view_preferences events blogs incoming_emails]

    misc_view_paths.each do |view_path|
      config.paths['app/views'].unshift("#{Rails.root}/app/packs/misc/#{view_path}/views")
      config.paths['app/helpers'].unshift("#{Rails.root}/app/packs/misc/#{view_path}/helpers")
    end

    config.paths['app/views'].unshift("#{Rails.root}/app/packs/misc/views")

    funds_view_paths = %w[funds spv spv_filings evergreen investor_onboardings capital_calls capital_commitments capital_distributions portfolios capital_distribution_payments capital_remittances investment_opportunities fund_reports side_letters financial_statements market_data derivatives debt compliance maker_checker payout_files]

    funds_view_paths.each do |view_path|
      config.paths['app/views'].unshift("#{Rails.root}/app/packs/funds/#{view_path}/views")
      config.paths['app/helpers'].unshift("#{Rails.root}/app/packs/funds/#{view_path}/helpers")
    end

    secondaries_view_paths = %w[secondary_sales offers interests]

    secondaries_view_paths.each do |view_path|
      config.paths['app/views'].unshift("#{Rails.root}/app/packs/secondaries/#{view_path}/views")
      config.paths['app/helpers'].unshift("#{Rails.root}/app/packs/secondaries/#{view_path}/helpers")
    end

    startup_view_paths = %w[investments aggregate_investments option_pools excercises deals funding_rounds kpis kpi_reports]

    startup_view_paths.each do |view_path|
      config.paths['app/views'].unshift("#{Rails.root}/app/packs/startups/#{view_path}/views")
      config.paths['app/helpers'].unshift("#{Rails.root}/app/packs/startups/#{view_path}/helpers")
    end

    ai_view_paths = %w[ai_rules chats agent_charts support_agents faqs guide_faqs ai_portfolio_reports assistants assistant_tasks report_insights customer_support_agent portfolio_company_dashboard portfolio_scoring_dashboard presentation_analyst_dashboard support_console ai_chat support_assistant jarvis agent_outbox distribution_actions jarvis_actions]

    ai_view_paths.each do |view_path|
      config.paths['app/views'].unshift("#{Rails.root}/app/packs/ai/#{view_path}/views")
      config.paths['app/helpers'].unshift("#{Rails.root}/app/packs/ai/#{view_path}/helpers")
    end

    # Integrations (openspec/changes/integration-connections): connections, activity, connectors
    # One folder per connector (slack, …) so a connector can contribute its own Simulators tab (D17)
    integrations_view_paths = %w[connections slack showcase capture salesforce xero xero_ledger document_storage plaid granola]

    integrations_view_paths.each do |view_path|
      config.paths['app/views'].unshift("#{Rails.root}/app/packs/integrations/#{view_path}/views")
      config.paths['app/helpers'].unshift("#{Rails.root}/app/packs/integrations/#{view_path}/helpers")
    end

    # This is to enable docker to access the app running on localhost
    # config.hosts << "host.docker.internal"

    config.to_prepare do
      Devise::Mailer.layout "mailer" # simple.haml or simple.erb
    end

    config.action_view.default_form_builder = "LocaleDateFormBuilder"

    config.cache_store = :solid_cache_store

    config.time_zone = 'New Delhi'
    config.active_support.to_time_preserves_timezone = :zone
    config.active_record.default_timezone = :local

    config.secret_key_base = Rails.application.credentials[:SECRET_KEY_BASE]

    config.active_job.queue_adapter = :sidekiq

    Rails.application.routes.default_url_options[:host] = ENV.fetch('HOST', nil)

    config.active_record.yaml_column_permitted_classes = [BigDecimal, Date, ActiveSupport::HashWithIndifferentAccess, Time, Symbol, Roo::Link, ActiveSupport::TimeWithZone, ActiveSupport::TimeZone, Money, Money::Currency, Money::Bank::VariableExchange, Money::RatesStore::Memory, Monitor, Enumerize::Value]

    config.action_mailer.smtp_settings = {
      address: ENV.fetch("SMTP_SERVER"),
      domain: ENV.fetch("DOMAIN", nil),
      port: 587,
      user_name: Rails.application.credentials[:SES_SMTP_USERNAME],
      password: Rails.application.credentials[:SES_SMTP_PASSWORD],
      authentication: :login,
      enable_starttls_auto: true
    }

    config.to_prepare do
      Devise::SessionsController.layout "devise"
      Devise::RegistrationsController.layout "devise"
      Devise::ConfirmationsController.layout "devise"
      Devise::UnlocksController.layout "devise"
      Devise::PasswordsController.layout "devise"
    end

    # ExceptionNotification::Rack is added once, by the gem's Engine (required from
    # config/initializers/exception_notification.rb, which also holds the email settings).
    # A second `middleware.use` here used to report every failing request twice.

    # We make sure that the ES index gets updated in the background.
    # This helps in reducing the impact to app if ES is down
    Chewy.request_strategy = :sidekiq

    # config.active_storage.replace_on_assign_to_many = false
    config.active_storage.analyzers = []
    config.active_storage.previewers = []
    # config.load_defaults 7.0 implicitly sets variant_processor to :vips (Rails changed the
    # default starting with 7.0). We don't use vips - imagemagick/mini_magick are what's
    # installed and exercised - so pin it explicitly rather than relying on that default.
    config.active_storage.variant_processor = :mini_magick

    # supports :s3, :s3_multipart, or :app
    config.upload_server = if ENV["UPLOAD_SERVER"].present?
                             ENV["UPLOAD_SERVER"].to_sym
                           elsif Rails.env.production?
                             :s3
                           else
                             :app
                           end

    # Active Record encryption — required by devise-two-factor for otp_secret.
    #
    # Local/test use hardcoded dev keys (safe — never used in production).
    # Staging/production read from Rails credentials. To add keys to an environment:
    #
    #   1. Generate keys (run once per environment, never reuse across envs):
    #        bundle exec rails db:encryption:init
    #
    #   2. Edit the credentials file for that environment, e.g. for staging.in:
    #        RAILS_ENV=staging EDITOR="nano" bundle exec rails credentials:edit --environment staging.in
    #      (substitute staging.us / production.in / production.us as needed)
    #
    #   3. Paste the block from step 1 under an `active_record_encryption:` key:
    #        active_record_encryption:
    #          primary_key: <value from step 1>
    #          deterministic_key: <value from step 1>
    #          key_derivation_salt: <value from step 1>
    #
    #   WARNING: Never rotate these keys after users have enrolled in 2FA — doing so
    #   permanently breaks decryption of all existing otp_secret values in the database.
    if Rails.env.local? || Rails.env.test?
      config.active_record.encryption.primary_key         = "83c289e1ed3247d95938943c48c9b5ac35dac2d6fa6fd8a942016c025e5c6714"
      config.active_record.encryption.deterministic_key   = "d7b7d8e9f1a2b3c4d5e6f7a8b9c0d1e2f3a4b5c6d7e8f9a0b1c2d3e4f5a6b7"
      config.active_record.encryption.key_derivation_salt = "a1b2c3d4e5f6a7b8c9d0e1f2a3b4c5d6e7f8a9b0c1d2e3f4a5b6c7d8e9f0a1"
    else
      enc = Rails.application.credentials.active_record_encryption
      config.active_record.encryption.primary_key         = enc.fetch(:primary_key)
      config.active_record.encryption.deterministic_key   = enc.fetch(:deterministic_key)
      config.active_record.encryption.key_derivation_salt = enc.fetch(:key_derivation_salt)
    end
  end
end
