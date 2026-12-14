# frozen_string_literal: true

# Enqueues KYC document extraction as a background job. Broadcasts real-time
# progress updates to the processing page via Turbo Streams as each document
# is processed, then signals completion so the page redirects to the form.
class KycDocExtractorJob < ApplicationJob
  queue_as :default

  # How long a finished extraction's redirect URL waits for the processing page to pick it up.
  REDIRECT_TTL = 1.hour.to_i

  # The "extraction done" marker lives in Redis (via Sidekiq's connection pool) because it
  # is written by the Sidekiq process and read by Puma. Neither process memory nor
  # Rails.cache works for that: dev/test run Rails.cache as :null_store, which drops writes.
  # The key carries TEST_ENV_NUMBER so parallel cucumber workers (each with its own DB but
  # overlapping KYC ids) never read each other's markers.
  def self.redirect_key(kyc_id)
    "kyc_extraction_done:#{Rails.env}#{ENV.fetch('TEST_ENV_NUMBER', nil)}:#{kyc_id}"
  end

  def self.store_redirect(kyc_id, url)
    Sidekiq.redis { |r| r.call("SET", redirect_key(kyc_id), url, "EX", REDIRECT_TTL) }
  end

  # Returns the stored redirect URL (or nil) and deletes it, so each completion redirects once.
  # GET + DEL rather than GETDEL: GETDEL needs Redis >= 6.2, and a double read is harmless.
  def self.consume_redirect(kyc_id)
    key = redirect_key(kyc_id)
    Sidekiq.redis do |r|
      url = r.call("GET", key)
      r.call("DEL", key) if url
      url
    end
  end

  # Drops a marker left by an earlier run that nobody consumed (e.g. the tab was closed),
  # so a fresh upload does not skip straight past the processing page.
  def self.clear_redirect(kyc_id)
    Sidekiq.redis { |r| r.call("DEL", redirect_key(kyc_id)) }
  end

  # The DOM ids on the KYC show page that a verify run updates (investor_kycs/_verification_bar)
  def self.verification_ping_id(kyc_id) = "kyc_verification_ping_#{kyc_id}"
  def self.verification_progress_id(kyc_id) = "kyc_verification_progress_#{kyc_id}"

  # @param mode [String] "extract" (doc-first upload, Re-extract: fill the form, then the processing page
  #   redirects) or "verify" (every Save: check what is saved; the show page's status bar follows it)
  # @param run_id [String, nil] verify only: the run KycVerificationStore.start_run recorded
  def perform(investor_kyc_id, support_agent_id, redirect_url, user_id = nil, mode = "extract", run_id = nil)
    # Two methods, not an early return: the extract run's ensure (redirect marker + processing-page broadcast)
    # must not run for a verify run — an early return would still run it, with no redirect URL
    if mode.to_s == "verify"
      perform_verify(investor_kyc_id, support_agent_id, run_id)
    else
      # Saving the KYC updates its search index, which Chewy refuses to do in a job without a strategy
      Chewy.strategy(:sidekiq) { perform_extract(investor_kyc_id, support_agent_id, redirect_url, user_id) }
    end
  end

  private

  # The extract run (doc-first upload, Re-extract): fill the form, then send the processing page on
  def perform_extract(investor_kyc_id, support_agent_id, redirect_url, user_id)
    investor_kyc = InvestorKyc.find(investor_kyc_id)
    investor_kyc.reload # ensure committed documents are visible

    progress_callback = build_progress_callback(investor_kyc_id)
    KycDocExtractorAgent.call(support_agent_id: support_agent_id, target: investor_kyc, progress_callback: progress_callback)

    # Journey invalidation for re-extract triggered by a fund-side user (not investor).
    # Skipped for first-time doc-first extraction (no user_id) since the form hasn't been reviewed yet.
    if user_id
      actor = User.find_by(id: user_id)
      if actor && !actor.curr_role_investor?
        investor_kyc.journey_invalidate(check_keys: "investor_kyc.review_kyc", reason: "KYC details changed after review",
                                        actor: actor, only_if_passed: "investor_kyc.review_kyc")
        investor_kyc.journey_undo_evaluate(note: "KYC details changed after review", started_at: Time.current, actor: actor)
      end
    end
  rescue StandardError => e
    Rails.logger.error("[KycDocExtractorJob] Extraction failed for KYC #{investor_kyc_id}: #{e.message}")
  ensure
    # Durable marker first: the processing page polls for it, which covers the job finishing
    # before the page's Turbo Stream subscription is open (the broadcast below is then lost).
    self.class.store_redirect(investor_kyc_id, redirect_url)

    # Fast path: an already-subscribed processing page redirects as soon as this arrives.
    Turbo::StreamsChannel.broadcast_replace_to(
      "kyc_extraction_#{investor_kyc_id}",
      target: "extraction_processing",
      html: %(<div id="extraction_processing"
                   data-controller="extraction-redirect"
                   data-extraction-redirect-url-value="#{redirect_url}"></div>)
    )
  end

  # A verify run (docs/kyc_doc_extractor/extract_before_form_verify_on_save.md, section 5.1). Its result is
  # stored, never only broadcast: the show page renders the status bar from the store on every load, so a
  # page that missed the broadcast, a refresh or a return visit all show the right state (decision 2).
  def perform_verify(investor_kyc_id, support_agent_id, run_id)
    investor_kyc = InvestorKyc.find(investor_kyc_id)
    result = KycDocExtractorAgent.call(support_agent_id:, target: investor_kyc, mode: :verify, run_id:,
                                       progress_callback: build_verify_progress_callback(investor_kyc))
    # A pipeline that stopped early (e.g. the agent record is gone) stored no result
    mark_could_not_run(investor_kyc, run_id, "The check stopped before it finished") if result.failure?
  rescue StandardError => e
    Rails.logger.error("[KycDocExtractorJob] Verification failed for KYC #{investor_kyc_id}: #{e.message}")
    # E8: the page must say the check could not finish, not keep showing "Checking…"
    mark_could_not_run(investor_kyc || InvestorKyc.find_by(id: investor_kyc_id), run_id, e.message)
  ensure
    # Content-free nudge: each open page reloads its own bar with its own login / magic-link token (R2)
    broadcast_verification_ping(investor_kyc_id)
  end

  # Records the run as failed — only if it is still the current run (a newer Save owns the bar otherwise)
  def mark_could_not_run(investor_kyc, run_id, message)
    return if investor_kyc.nil?

    KycVerificationStore.merge_verification(investor_kyc, { "state" => "could_not_run", "error" => message.to_s.truncate(200) },
                                            only_for_run: run_id)
  rescue StandardError => e
    Rails.logger.error("[KycDocExtractorJob] Could not record the failed run for KYC #{investor_kyc.id}: #{e.message}")
  end

  # Replaces the show page's hidden ping element; the page's verification-watch controller sees the new
  # version and reloads the status bar from its own URL. No KYC data goes over the socket.
  def broadcast_verification_ping(kyc_id)
    kyc = InvestorKyc.find_by(id: kyc_id)
    return if kyc.nil?

    ping_id = self.class.verification_ping_id(kyc_id)
    Turbo::StreamsChannel.broadcast_replace_to(
      kyc, :verification, target: ping_id,
                          html: %(<span id="#{ping_id}" hidden data-verification-watch-target="ping" data-version="#{Time.current.to_f}"></span>)
    )
  rescue StandardError => e
    Rails.logger.debug { "[KycDocExtractorJob] Verification ping error: #{e.message}" }
  end

  # Live progress for the status bar ("Checking your documents — PAN Card (2 of 4)…"). Document names and
  # counts only. Pages without a socket (magic link after 2 hours, V21) simply see "Checking…" (R8).
  def build_verify_progress_callback(investor_kyc)
    target = self.class.verification_progress_id(investor_kyc.id)

    lambda do |step:, doc: nil, current: nil, total: nil, **|
      label = { validating: "Checking", cross_verifying: "Cross-checking", checking_freshness: "Checking the date of" }[step] || "Checking"
      count = current && total ? " (#{current} of #{total})" : ""
      text  = ERB::Util.html_escape("#{label} #{doc}#{count}…")
      Turbo::StreamsChannel.broadcast_replace_to(investor_kyc, :verification, target:,
                                                                              html: %(<span id="#{target}">#{text}</span>))
    rescue StandardError => e
      Rails.logger.debug { "[KycDocExtractorJob] Verify progress broadcast error: #{e.message}" }
    end
  end

  # Builds a lambda that broadcasts Turbo Stream progress updates to the
  # processing page. Called by the agent at each document/step boundary.
  #
  # @param kyc_id [Integer] the InvestorKyc id for the stream channel
  # @return [Proc] callable with keyword args (step:, doc:, current:, total:, completed:)
  def build_progress_callback(kyc_id)
    stream = "kyc_extraction_#{kyc_id}"

    lambda do |step:, doc: nil, current: nil, total: nil, initial_total: nil, completed: []|
      html = render_progress_html(step: step, doc: doc, current: current, total: total, initial_total: initial_total, completed: completed)
      Turbo::StreamsChannel.broadcast_replace_to(stream, target: "extraction_progress", html: html)
    rescue StandardError => e
      Rails.logger.debug("[KycDocExtractorJob] Progress broadcast error: #{e.message}")
    end
  end

  # Renders the progress HTML fragment for a Turbo Stream replace.
  #
  # @return [String] HTML string for the #extraction_progress div
  def render_progress_html(step:, doc:, current:, total:, initial_total: nil, completed:)
    pct = current && total&.positive? ? (current.to_f / total * 100).round : 0

    step_labels = {
      extracting: "Extracting",
      extracted: "Extracted",
      cross_verifying: "Cross-verifying",
      checking_freshness: "Checking freshness"
    }
    step_label = step_labels[step] || step.to_s.humanize

    # D19: show note when conditional docs became visible after extraction populated parent values
    extra_count = initial_total && total && total > initial_total ? total - initial_total : 0
    extra_note  = extra_count.positive? ? "<div class=\"small text-muted mb-2\">#{extra_count} more #{"document".pluralize(extra_count)} detected from extracted data</div>" : ""

    completed_html = completed.map do |entry|
      icon = '<i class="ti ti-check text-success me-1"></i>'
      "#{icon}<strong>#{ERB::Util.html_escape(entry[:doc])}</strong> — #{ERB::Util.html_escape(entry[:step].to_s.humanize)}"
    end.join("<br>")

    <<~HTML
      <div id="extraction_progress">
        <p class="fw-semibold mb-2">
          #{ERB::Util.html_escape(step_label)}: #{ERB::Util.html_escape(doc)}#{"…" if %i[extracting cross_verifying checking_freshness].include?(step)}
        </p>
        #{"<div class=\"fw-semibold mb-2\">Document #{current} of #{total}</div>" if current && total}
        #{extra_note}
        <div class="progress mb-3" style="height:5px;border-radius:99px;">
          <div class="progress-bar" role="progressbar"
               style="width:#{pct}%;background:linear-gradient(90deg,#2563eb,#7c3aed);transition:width 0.4s ease;"
               aria-valuenow="#{pct}" aria-valuemin="0" aria-valuemax="100"></div>
        </div>
        #{"<div class=\"small text-muted\">#{completed_html}</div>" if completed_html.present?}
      </div>
    HTML
  end
end
