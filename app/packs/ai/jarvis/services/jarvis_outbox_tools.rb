# frozen_string_literal: true

# The four Outbox tools of Jarvis (add-jarvis-outbox phase 6, D32, D39, D40). Jarvis DRAFTS reminders and PROPOSES what to do with
# them; it never sends and has no tool that confirms. A proposal becomes an Approve card on the panel; the person taps it, the
# approval popup opens (the same one as the Outbox screens) and only their passkey applies it.
#
#   draft_capital_call_reminders(capital_call_id, investor_ids?, note?)   the call and its remittances come through the user's Pundit scope
#   draft_kyc_reminders(call_ref, note?)                                   the KYC ids come ONLY from the cached rows of a list_investor_kycs lookup
#   list_outbox(batch_ref?)                                                the drafts of a batch, re-checked now (a paid one is withdrawn)
#   propose_outbox_decision(batch_ref, send?, hold?, discard?, said_count?) names matched inside the batch with JarvisNameFold
#
# Every tool looks like a lookup to JarvisToolRunner (name, description, parameters_schema, check, execute): it is counted against the
# session's limits, recorded as a JarvisLookup row, cached by call_ref and replayed on a repeat. execute answers
# { "data", "rows" => what the cache keeps, "words" => what the model hears, "screen_html", "slot" => "outbox" }.
#
# Nothing the model sends is trusted as a record: an id is looked up through policy_scope as the session's user, a KYC id must be in a
# lookup the server cached, and a name must match a draft of the batch (the batch itself is fetched through the user's scope, so another
# firm's batch reads as "not found or no access", X230).
#
# @see openspec/changes/add-jarvis-outbox/design.md (D40, card ①), business-rules.md H218-H222, E250-E262, X226-X230
module JarvisOutboxTools
  NAMES = JarvisToolDeclarations::OUTBOX.keys.freeze
  NOT_FOUND = McpRecordLookup::NOT_FOUND
  BATCH_REF = /\AOB-[A-Z0-9]{4}\z/
  KYC_LOOKUP = "list_investor_kycs"
  NO_LATE_REPORTS = "No KPI report is past a due date: nothing drafted. A report has a due date only if days to report was set before it was asked for. " \
                    "Name the companies to remind them anyway."
  NO_KPI_ACCESS = "This user does not have access to KPIs, so no KPI reminder can be drafted."
  MAX_NAMES = AgentOutboxDraft::MAX_BATCH
  CARD = "jarvis/outbox_batch"
  APPROVAL_CARD = "jarvis/outbox_approval_card"
  # A card shows this many investors, then "and N more"
  CARD_ROWS = 10
  LIST_ROWS = 30

  NameMatch = Struct.new(:messages, :problem, keyword_init: true)

  # One of the four tools
  class Tool
    attr_reader :name

    def initialize(name, user, session)
      @name = name
      @user = user
      @session = session
      @call_ref = nil
      @turn_seq = 0
      @page_scope = nil
    end

    def description = JarvisToolDeclarations::OUTBOX.fetch(name)[:description]
    def parameters_schema = JarvisToolDeclarations::OUTBOX.fetch(name)[:parameters].deep_stringify_keys

    # The runner hands over what only it knows: this call's reference and turn, and the session's page limit (only the draft tools use it)
    def bind(call_ref:, turn_seq:, page_scope: nil)
      @call_ref = call_ref
      @turn_seq = turn_seq
      @page_scope = page_scope
    end

    # @return [String, nil] why the arguments are no good, in words the model can act on (nothing is used up)
    def check(args)
      allowed = parameters_schema["properties"].keys
      unknown = args.keys - allowed
      return "unknown argument: #{unknown.join(', ')}. Allowed: #{allowed.join(', ')}" if unknown.any?

      send("check_#{name}", args)
    end

    def execute(**args)
      args = args.stringify_keys
      send(name, args)
    end

    private

    # ---- Checks ------------------------------------------------------------------------------------------------------------

    def check_draft_capital_call_reminders(args)
      return "capital_call_id is required (the id of a capital call from list_capital_calls)" unless args["capital_call_id"].to_s.match?(/\A\d+\z/)

      ids = args["investor_ids"]
      return "investor_ids must be a list of investor ids" unless ids.nil? || (ids.is_a?(Array) && ids.size <= MAX_NAMES && ids.all? { |id| id.to_s.match?(/\A\d+\z/) })

      note_problem(args)
    end

    def check_draft_kyc_reminders(args)
      return "call_ref is required (the call_ref of a list_investor_kycs lookup)" if args["call_ref"].to_s.strip.empty?

      note_problem(args)
    end

    def check_draft_kpi_report_reminders(args)
      ids = args["portfolio_company_ids"]
      # An empty list is "none of them", which must not become "all of them"
      return "portfolio_company_ids is empty: name the companies, or leave it out for every one past its due date" if ids == []
      return "portfolio_company_ids must be a list of company ids" unless ids.nil? || (ids.is_a?(Array) && ids.size <= MAX_NAMES && ids.all? { |id| id.to_s.match?(/\A\d+\z/) })

      "as_of must be a date as YYYY-MM-DD" unless args["as_of"].nil? || PortfolioCompanyReading.whole_date(args["as_of"])
    rescue Date::Error
      "as_of must be a date as YYYY-MM-DD"
    end

    def check_list_outbox(args)
      batch_problem(args["batch_ref"], required: false)
    end

    def check_propose_outbox_decision(args)
      problem = batch_problem(args["batch_ref"], required: true)
      return problem if problem

      %w[send hold discard].each do |key|
        value = args[key]
        next if value.nil? || (key == "send" && value == "all")
        return "#{key} must be a list of investor names#{' (or [\"all\"])' if key == 'send'}" unless value.is_a?(Array) && value.size <= MAX_NAMES && value.all?(String)
      end
      "said_count must be a whole number" unless args["said_count"].nil? || args["said_count"].to_s.match?(/\A\d+\z/)
    end

    def note_problem(args)
      "note must be text" unless args["note"].nil? || args["note"].is_a?(String)
    end

    def batch_problem(ref, required:)
      return ("batch_ref is required (like OB-7K2Q)" if required) if ref.to_s.strip.empty?

      "batch_ref looks like OB-7K2Q" unless ref.to_s.strip.upcase.match?(BATCH_REF)
    end

    # ---- Drafting ------------------------------------------------------------------------------------------------------------

    # H218, E258, E259, X227, X228
    def draft_capital_call_reminders(args)
      kind = AgentOutboxKinds.fetch("capital_call_reminder")
      # X227 — the call is fetched through the user's own scope: an id from another firm, or one they may not see, reads as missing
      call = Pundit.policy_scope!(@user, CapitalCall).find_by(id: args["capital_call_id"].to_i)
      return said(NOT_FOUND) unless call

      remittances = kind.records_for(@user).where(capital_call_id: call.id)
      limited = limit_to_page_for_call(call, remittances)
      return said(limited) if limited.is_a?(String)

      remittances = limited
      stray = []
      asked = Array(args["investor_ids"]).map(&:to_i).uniq
      if asked.any?
        # X228 — an id that is not an investor of THIS call is ignored and named, never drafted
        on_call = remittances.where(investor_id: asked).distinct.pluck(:investor_id)
        stray = asked - on_call
        return said("None of those investors is on #{call}: nothing drafted.") if on_call.empty?

        remittances = remittances.where(investor_id: on_call)
      end

      result = AgentOutboxDraft.call(kind: kind.key, records: remittances, user: @user, note: args["note"], source: "jarvis", jarvis_session: @session, turn_seq: @turn_seq)
      describe_drafts(result, label: call.to_s, stray: stray)
    end

    # H221, E260 — the KYC ids are those of the lookup's own cached rows
    def draft_kyc_reminders(args)
      entry = JarvisResultCache.read(@session, args["call_ref"].to_s.strip)
      return said(JarvisToolRunner::UNKNOWN_REFERENCE) unless entry
      return said("That lookup has no KYCs.") unless entry["tool"] == KYC_LOOKUP && entry["columns"].to_a.include?("id")

      ids = entry["rows"].filter_map { |row| row["id"].to_s[/\A\d+\z/]&.to_i }.uniq
      return said("That lookup has no KYCs.") if ids.empty?

      kind = AgentOutboxKinds.fetch("kyc_reminder")
      kycs = kind.records_for(@user).where(id: ids)
      limited = limit_to_page_for_kycs(entry, kycs)
      return said(limited) if limited.is_a?(String)

      result = AgentOutboxDraft.call(kind: kind.key, records: limited, user: @user, note: args["note"], source: "jarvis", jarvis_session: @session, turn_seq: @turn_seq)
      describe_drafts(result, label: nil, stray: [])
    end

    # The companies named, or every one past its due date. One reminder for each company, about its latest unanswered request: a company that
    # owes four quarters gets one email, not four
    def draft_kpi_report_reminders(args)
      kind = AgentOutboxKinds.fetch("kpi_report_reminder")
      return said(NO_KPI_ACCESS) unless Pundit.policy(@user, KpiReport).index?

      # Reports come through the user's own scope, so another firm's company id finds nothing
      owed = kind.candidates(kind.records_for(@user)).owed
      if @page_scope
        return said(JarvisPageScope.refusal_for(@page_scope)) unless @page_scope["type"] == "Investor"

        owed = owed.where(portfolio_company_id: @page_scope["id"].to_i)
      end
      ids = Array(args["portfolio_company_ids"]).map(&:to_i).uniq
      owed = ids.any? ? owed.where(portfolio_company_id: ids) : owed.late
      owed = owed.where(as_of: PortfolioCompanyReading.whole_date(args["as_of"])) if args["as_of"]
      # One for each company: the newest that is late, else the newest there is. December's request must not hide September, 37 days late
      requests = owed.unscope(:order).order(as_of: :desc, id: :desc).pluck(:id, :due_on, :portfolio_company_id)
      latest = requests.partition { |_id, due_on, _company| due_on&.past? }.flatten(1).uniq(&:last)
      unasked = nothing_owed(ids - latest.map(&:last))
      return said(ids.any? ? "Nothing drafted. #{unasked}" : NO_LATE_REPORTS) if latest.empty?

      result = AgentOutboxDraft.call(kind: kind.key, records: kind.records_for(@user).where(id: latest.map(&:first)), user: @user, source: "jarvis", jarvis_session: @session,
                                     turn_seq: @turn_seq)
      describe_drafts(result, label: "KPI figures", stray: [], also: unasked)
    end

    # The companies named that no reminder can go to: left out silently, the user thinks they were chased
    def nothing_owed(ids)
      return if ids.empty?

      names = Pundit.policy_scope!(@user, Investor).portfolio_companies.where(id: ids).unscope(:order).pluck(:investor_name)
      unknown = ids.size - names.size
      [("Not drafted, no unanswered KPI request: #{names.to_sentence}. A request is sent from the company's KPI reports page." if names.any?),
       ("#{unknown} #{'id'.pluralize(unknown)} not found or no access." if unknown.positive?)].compact.join(" ")
    end

    # "This page" — the draft lookup respects the session's page limit like every other lookup (JarvisPageScope).
    # @return [ActiveRecord::Relation, String] the remittances left, or the refusal sentence
    def limit_to_page_for_call(call, remittances)
      scope = @page_scope
      return remittances unless scope

      id = scope["id"].to_i
      case scope["type"]
      when "CapitalCall" then id == call.id ? remittances : JarvisPageScope.other_record_refusal(scope)
      when "Fund" then id == call.fund_id ? remittances : JarvisPageScope.other_record_refusal(scope)
      when "Investor" then remittances.where(investor_id: id)
      when "CapitalCommitment" then remittances.where(capital_commitment_id: id)
      when "CapitalRemittance" then remittances.where(id:)
      else JarvisPageScope.refusal_for(scope)
      end
    end

    # The KYC lookup was cached under the page limit of its time: it still covers only the page when the label is the same; otherwise it is
    # narrowed here for the types that can be, and refused for the rest
    def limit_to_page_for_kycs(entry, kycs)
      scope = @page_scope
      return kycs unless scope
      return kycs if entry["page_scope"].present? && entry["page_scope"] == JarvisPageScope.label(scope)

      case scope["type"]
      when "Investor" then kycs.where(investor_id: scope["id"].to_i)
      when "InvestorKyc" then kycs.where(id: scope["id"].to_i)
      else JarvisPageScope.refusal_for(scope)
      end
    end

    def describe_drafts(result, label:, stray:, also: nil)
      return said(result.refusal) unless result.ok?

      notes = []
      notes << "not on this call, ignored: #{stray.size} investor id#{'s' unless stray.one?}" if stray.any?
      notes << "not drafted: #{skips_sentence(result.skipped)}" if result.skipped.any?
      notes << also if also
      return said(["Nothing was drafted#{" for #{label}" if label}.", *notes].join(" ")) if result.drafted.empty?

      rows = result.drafted.map { |message| row_of(message) }
      words = "Drafted #{result.drafted.size} reminder#{'s' unless result.drafted.one?} in batch #{result.batch_ref}#{" for #{label}" if label}. " \
              "Nothing is sent: they wait in the Outbox for the user to approve them on screen. #{notes.join('. ')}".strip
      { "data" => {}, "rows" => rows, "words" => words, "screen_html" => batch_card(result.batch_ref, label, rows, result.skipped), "slot" => "outbox" }
    end

    def skips_sentence(skipped)
      shown = skipped.first(5).map { |skip| "#{skip[:name]} (#{skip[:detail]})" }
      shown << "and #{skipped.size - 5} more" if skipped.size > 5
      shown.join(", ")
    end

    def row_of(message)
      { "investor" => message.investor.investor_name, "about" => (message.kind_definition.record_label(message.record) if message.record), "outstanding" => helpers.outbox_amount(message), "status" => message.display_status, "batch" => message.batch_ref }
    end

    def batch_card(batch_ref, label, rows, skipped)
      locals = { batch_ref: batch_ref, label: label ? "Reminders for #{label}" : "Reminders", rows: rows.first(CARD_ROWS),
                 more: [rows.size - CARD_ROWS, 0].max, skipped: skips_sentence(skipped).presence, total: rows.size }
      ApplicationController.render(partial: CARD, formats: [:html], locals:)
    end

    # ---- Reading ---------------------------------------------------------------------------------------------------------------

    # E257 — the batch is read again before it is described: a draft whose reminder no longer applies is withdrawn now
    def list_outbox(args)
      ref = args["batch_ref"].to_s.strip.upcase
      return list_recent if ref.empty?

      messages = batch_messages(ref)
      return said(NOT_FOUND) if messages.empty?

      withdrawn = AgentOutboxProposal.withdraw_ineligible(messages.select(&:open?))
      # A draft withdrawn just now is named in the words, not listed as a row (E257)
      rows = messages.reject { |message| withdrawn.include?(message) }.map { |message| row_of(message) }
      counts = messages.group_by(&:display_status).transform_values(&:size).map { |status, n| "#{n} #{status}" }.to_sentence
      notes = withdrawn.map { |m| "#{m.investor.investor_name} withdrawn: #{m.status_detail.to_s.downcase}" }
      words = ["Batch #{ref}: #{counts}.", *notes, "Only a status of sent means an email went out."].join(" ")
      live = messages.select(&:open?)
      html = live.any? ? batch_card(ref, nil, live.map { |m| row_of(m) }, []) : nil
      { "data" => {}, "rows" => rows, "words" => words, "screen_html" => html, "slot" => ("outbox" if html) }
    end

    def list_recent
      messages = AgentOutboxKinds.with_records(Pundit.policy_scope!(@user, AgentOutboxMessage).includes(:investor).order(id: :desc).limit(LIST_ROWS).to_a)
      return said("The Outbox has no drafts.") if messages.empty?

      counts = messages.group_by(&:display_status).transform_values(&:size).map { |status, n| "#{n} #{status}" }.to_sentence
      { "data" => {}, "rows" => messages.map { |message| row_of(message) }, "words" => "The newest #{messages.size} drafts: #{counts}. Only a status of sent means an email went out." }
    end

    def batch_messages(ref)
      AgentOutboxKinds.with_records(Pundit.policy_scope!(@user, AgentOutboxMessage).for_batch(ref).includes(:investor).order(:id).to_a)
    end

    # ---- Proposing ---------------------------------------------------------------------------------------------------------------

    # H219, E252-E256, X229, X230 — names are matched inside the batch only; the proposal is the same one the Outbox screen makes
    def propose_outbox_decision(args)
      ref = args["batch_ref"].to_s.strip.upcase
      messages = batch_messages(ref)
      return said(NOT_FOUND) if messages.empty?

      AgentOutboxProposal.withdraw_ineligible(messages.select(&:open?))
      live = messages.select(&:open?)
      return said("No drafts in #{ref} are waiting any more (#{messages.group_by(&:display_status).transform_values(&:size).map { |s, n| "#{n} #{s}" }.to_sentence}).") if live.empty?

      hold = match_names(args["hold"], live)
      return said(hold.problem) if hold.problem

      discard = match_names(args["discard"], live)
      return said(discard.problem) if discard.problem

      sending = args["send"]
      send = if ["all", ["all"]].include?(sending) then NameMatch.new(messages: live - hold.messages - discard.messages)
             else match_names(sending, live)
             end
      return said(send.problem) if send.problem

      decide(ref, send.messages, hold.messages, discard.messages, said_count: args["said_count"])
    end

    def decide(ref, send, hold, discard, said_count:)
      return said("The same name can't be both sent and held or discarded: say which.") if send.intersect?(hold) || send.intersect?(discard) || hold.intersect?(discard)

      # X229 — another colleague's drafts are only proposed for what this user may send; the rest are named and left out
      permitter = AgentOutboxMessagePolicy::Permitter.new(@user)
      denied = (send + hold + discard).reject { |message| permitter.permitted?(message) }
      send, hold, discard = [send, hold, discard].map { |list| list - denied }
      notes = []
      notes << "not permitted for this user, left out: #{denied.map { |m| m.investor.investor_name }.to_sentence}" if denied.any?
      notes << "count differs: #{send.size} to send, you said #{said_count}" if said_count && said_count.to_i != send.size

      outcome = AgentOutboxProposal.call(user: @user, send_ids: send.map(&:id), hold_ids: hold.map(&:id), discard_ids: discard.map(&:id), source: "jarvis",
                                         jarvis_session: @session, turn_seq: @turn_seq)
      return said([outcome.refusal, "Nothing was proposed, nothing was sent.", *notes].join(" ")) unless outcome.ok?

      approval = outcome.approval
      left_out = outcome.withdrawn.map { |m| m.investor.investor_name }
      notes << "no longer eligible, left out: #{left_out.to_sentence}" if left_out.any?
      sending = send.reject { |m| outcome.withdrawn.include?(m) }
      words = "Proposal ready for batch #{ref}: #{sending.size} to send, #{hold.size} held#{", #{discard.size} discarded" if discard.any?}. " \
              "It is on screen as an Approve card. You cannot approve it: the user must tap Approve and confirm with their passkey. " \
              "Nothing is sent yet. #{notes.join('. ')}".strip
      html = ApplicationController.render(partial: APPROVAL_CARD, formats: [:html],
                                          locals: { approval:, batch_ref: ref, sending: names_of(sending), holding: names_of(hold), discarding: names_of(discard),
                                                    notes: notes, minutes: (AgentOutboxApproval::TTL / 60).to_i })
      { "data" => {}, "rows" => [], "words" => words, "screen_html" => html, "slot" => "outbox" }
    end

    def names_of(messages) = messages.map { |m| m.investor.investor_name }

    # E252-E254 — each name is folded like a spoken name and must match a draft of THIS batch: exactly, or by words the name contains
    # ("Arora" in "Arora Holdings"). Two matches ask which; none says so and offers the nearest.
    def match_names(names, live)
      names = Array(names).map { |text| text.to_s.squish }.compact_blank
      found = []
      names.each do |text|
        matches = candidates_for(text, live)
        return NameMatch.new(problem: unmatched(text, live)) if matches.empty?
        return NameMatch.new(problem: "Which #{text}: #{matches.map { |m| m.investor.investor_name }.to_sentence(two_words_connector: ' or ', last_word_connector: ', or ')}?") if matches.size > 1

        found << matches.first
      end
      NameMatch.new(messages: found.uniq)
    end

    def candidates_for(text, live)
      wanted = JarvisNameFold.tokens(text)
      return [] if wanted.empty?

      folded = live.index_with { |message| JarvisNameFold.tokens(message.investor.investor_name) }
      exact = live.select { |message| folded[message] == wanted }
      return exact if exact.any?

      live.select { |message| (wanted - folded[message]).empty? }
    end

    def unmatched(text, live)
      nearest = nearest_name(text, live)
      "I don't see #{text} in these reminders#{" — did you mean #{nearest}?" if nearest}"
    end

    # The batch's investor whose name is closest to what was said (by words, so "Bluebell" finds "Bluepeak Capital")
    def nearest_name(text, live)
      wanted = JarvisNameFold.tokens(text)
      best = live.filter_map do |message|
        distance = wanted.product(JarvisNameFold.tokens(message.investor.investor_name)).map { |a, b| DidYouMean::Levenshtein.distance(a, b) }.min
        [distance, message.investor.investor_name] if distance
      end.min_by(&:first)
      best&.last if best && best.first <= [wanted.map(&:length).max.to_i / 2, 2].max
    end

    def said(text) = { "data" => {}, "rows" => [], "words" => text }

    def helpers = ApplicationController.helpers
  end

  # @return [Hash{String => Tool}]
  def self.for(user:, session:)
    NAMES.index_with { |name| Tool.new(name, user, session) }
  end
end
