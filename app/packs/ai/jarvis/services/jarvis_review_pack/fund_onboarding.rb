# frozen_string_literal: true

# The pack for "who is blocking the close of Fund II?" (reviews design §3.7, rule ids ONB-*). The id is the fund's. Pure Ruby (all of the fund's commitments are read, narrow columns, no row cap; only the named lists are capped, at NAMED) over what the
# onboarding wizard leaves behind: each commitment (onboarding_completed, investor_kyc_id), the KYC it points
# to (verified, expiry, docs, submission status, AML) and the Documents on the commitment (sent_for_esign, esign_status, sent_for_esign_date: the only place the e-sign state is really written;
# the commitment's own esign_required / esign_completed columns are never set by the app and are not read).
#
# Read as the user: the fund, the commitments, the KYCs and the documents all come through the user's Pundit scope, and an investor-role
# user (who is not offered the KYC and commitment tools) finds the fund missing, as for every other review. Only named columns are read
# (never PAN, bank or address), and the documents table is asked only for the commitments' own rows and one column.
#
# A commitment is "blocked" by what is outstanding on it: onboarding not completed, no KYC linked, KYC not verified, AML not cleared,
# KYC expired, documents unsigned. The flags say how many and for how long; the last section says who has more than one thing open, which
# is the chase list. Whether the LP or the fund has to act is worked out here: a KYC that was submitted and is waiting for verification
# is the fund's to do, a link sent and never submitted is the investor's.
class JarvisReviewPack::FundOnboarding # rubocop:disable Style/ClassAndModuleChildren
  include JarvisReviewPack::Configurable

  SECTIONS = ["Where onboarding stands", "KYC and AML", "Documents and signatures", "Who to chase"].freeze
  # Now setting(:names_per_line), from the firm's review template; the default is in config/jarvis_review_settings.yml
  # Onboarding incomplete for longer than this is "high"; a KYC link or submission waiting longer than STUCK_DAYS is "stuck"
  # Now setting(:stale_days), from the firm's review template; the default is in config/jarvis_review_settings.yml
  # Now setting(:stuck_days), from the firm's review template; the default is in config/jarvis_review_settings.yml
  # Now setting(:kyc_expiry_days), from the firm's review template; the default is in config/jarvis_review_settings.yml
  # AML values the application stores (InvestorKyc::AML_STATUSES): no_match is clear, potential_match needs a person
  AML_CLEAR = "no_match"
  ESIGN_DEAD = Document::RESEND_FOR_ESIGN_STATUSES.freeze
  # Plain words for each blocker, the table's comment column
  REASONS = { onboarding: "Onboarding not complete", no_kyc: "No KYC linked", kyc_unverified: "KYC not verified", kyc_docs: "KYC documents missing",
              aml: "AML not cleared", aml_unscreened: "No AML result", kyc_expired: "KYC expired", unsigned: "Documents not signed" }.freeze
  READ_ERROR = "The fund's commitments could not be read, so nothing about onboarding was checked."

  # esign: :ok, :pending (a request out, aged from esign_since), :dead (the latest request failed/expired/cancelled and nothing newer or completed
  # replaced it) or :none (no document of any kind on the commitment)
  Row = Struct.new(:id, :investor, :committed, :since, :onboarded, :kyc_id, :kyc, :esign, :esign_since, :blockers, keyword_init: true)
  Kyc = Struct.new(:id, :verified, :expiry, :docs, :status, :aml, :link_sent, :submitted, :reminded, keyword_init: true)

  # @return [::Fund, nil] only when the user's scope and policy both let them see it
  def self.find(user, id)
    number = Integer(id.to_s, exception: false)
    fund = number && Pundit.policy_scope(user, ::Fund).find_by(id: number)
    fund if fund && Pundit.policy(user, fund).show?
  end

  # @return [String, nil]
  def self.subject_for(user, id)
    fund = find(user, id)
    fund && "investor onboarding of #{fund.name}"
  end

  def initialize(user:, id:, on_step: nil)
    @user = user
    @id = id
    @on_step = on_step
    @today = Time.zone.today
    @sheet = JarvisReviewPack::Sheet.new(@today)
  end

  # @return [JarvisReviewPack::Pack, nil] nil when the user cannot see the fund or the reading tools are not offered to them
  def build
    @fund = self.class.find(@user, @id)
    return nil unless @fund

    tools = McpToolBridge.tools_for(user: @user, entity: @user.entity).index_by(&:name)
    return nil unless tools["list_capital_commitments"] && tools["list_investor_kycs"]

    @currency = @fund.currency
    @on_step&.call("Reading the fund's commitments")
    rows, total = read_rows
    if rows
      @on_step&.call("Reading each investor's KYC and signatures")
      attach_kyc(rows)
      attach_esign(rows)
      @on_step&.call("Checking who is blocking the close")
      checks(rows, total)
    else
      @sheet.flag("medium", SECTIONS[0], READ_ERROR, [@sheet.fact("Commitments read", 0)], kind: "data", key: "commitments_unread")
    end
    build_layout(rows)
    JarvisReviewPack::Pack.new(kind: "fund_onboarding", id: @fund.id, subject: "investor onboarding of #{@fund.name}", as_of: @today,
                               sections: SECTIONS, facts: @sheet.facts, flags: @sheet.ordered_flags, layout: @sheet.layout.to_h)
  end

  private

  def fund_action = ["Open fund", "/funds/#{@fund.id}"]

  # The first investor's commitment page: the screen where onboarding, KYC link and documents are handled
  def commitment_action(list) = list.empty? ? nil : ["Open commitment", "/capital_commitments/#{list.first.id}"]

  def kyc_action(list)
    row = list.find(&:kyc_id)
    row && ["Open KYC", "/investor_kycs/#{row.kyc_id}"]
  end

  def actions_for(list) = [commitment_action(list), kyc_action(list)].compact

  # ---- Reading ------------------------------------------------------------------------------------------------------------------

  def commitments = Pundit.policy_scope(@user, ::CapitalCommitment).where(fund_id: @fund.id)

  # The whole fund, narrow columns only; oldest first so the named lists keep the longest waits
  # @return [Array(Array<Row>, Integer), nil]
  def read_rows
    list = commitments.order(:commitment_date, :id)
                      .pluck(:id, :investor_name, :committed_amount_cents, :commitment_date, :created_at, :onboarding_completed, :investor_kyc_id)
    rows = list.map do |id, name, cents, date, created, done, kyc_id|
      Row.new(id: id, investor: name.to_s, committed: (cents.to_d / 100).round(2), since: date || created.to_date, onboarded: done == true,
              kyc_id: kyc_id, esign: :ok, blockers: [])
    end
    [rows, rows.size]
  rescue ActiveRecord::ActiveRecordError
    nil
  end

  def attach_kyc(rows)
    ids = rows.filter_map(&:kyc_id).uniq
    found = Pundit.policy_scope(@user, ::InvestorKyc).where(id: ids)
                  .pluck(:id, :verified, :expiry_date, :docs_completed, :submission_status, :aml_status, :link_sent_at, :submitted_at, :reminder_sent)
                  .to_h do |id, verified, expiry, docs, status, aml, link, submitted, reminded|
      [id, Kyc.new(id: id, verified: verified == true, expiry: expiry, docs: docs == true, status: status.to_s, aml: aml.to_s, link_sent: link&.to_date,
                   submitted: submitted&.to_date, reminded: reminded == true)]
    end
    rows.each { |row| row.kyc = found[row.kyc_id] }
  end

  # The e-sign state of each commitment comes from its Documents. Per document name: a completed document settles it (earlier dead requests
  # are ignored); otherwise the latest e-sign request decides: still active = pending (aged from sent_for_esign_date), failed / expired /
  # cancelled / voided = dead. A commitment with no document at all is :none.
  def attach_esign(rows)
    docs = Pundit.policy_scope(@user, ::Document).where(owner_type: "CapitalCommitment", owner_id: rows.map(&:id))
                 .pluck(:owner_id, :name, :sent_for_esign, :esign_status, :sent_for_esign_date, :created_at).group_by(&:first)
    rows.each do |row|
      mine = docs[row.id]
      next row.esign = :none if mine.blank?

      state, since = esign_state(mine)
      row.esign = state
      row.esign_since = since
    end
  end

  # @return [Array(Symbol, Date, nil)] worst state across the commitment's document names
  def esign_state(mine)
    found = mine.group_by { |doc| doc[1].to_s }.filter_map do |_name, group|
      sent = group.select { |doc| doc[2] == true }
      next if sent.empty? || sent.any? { |doc| Document::ESIGN_COMPLETED_STATUSES.include?(doc[3].to_s.downcase) }

      latest = sent.max_by { |doc| doc[4] || doc[5] }
      status = latest[3].to_s.downcase
      next [:dead, (latest[4] || latest[5]).to_date] if ESIGN_DEAD.include?(status)

      [:pending, (latest[4] || latest[5]).to_date] if Document::ESIGN_ACTIVE_STATUSES.include?(status)
    end
    return [:ok, nil] if found.empty?

    found.min_by { |state, _| state == :dead ? 0 : 1 } # a dead request has to be re-sent, so it wins
  end

  # ---- The layout: verdict, tiles and the stuck-investors table ---------------------------------------------------------------------
  # Why: the owner wants to see at a glance who is holding up the close and whose move it is. Everything is worked out here from the
  # rows and KYCs already read (no new queries), and formatted in Ruby, never by the model.

  # Who has to act on a stuck investor: the investor while their KYC link is out and unsubmitted, else the fund team
  def waiting_on(row)
    kyc = row.kyc
    return "Investor" if (kyc && !kyc.verified && %w[link_sent draft_saved].include?(kyc.status)) || row.esign == :pending
    return "Fund team" if row.blockers.any?

    ""
  end

  # The date the wait counts from: the KYC link (or submission), an e-sign request, else the commitment
  def waiting_since(row)
    row.kyc&.submitted || row.kyc&.link_sent || row.esign_since || row.since
  end

  def build_layout(rows)
    layout = @sheet.layout
    unless @rows
      layout.verdict("The fund's commitments could not be read, so onboarding was not checked.", tone: "warn") if rows.nil?
      return
    end

    stuck = @rows.select { |row| row.blockers.any? }.sort_by { |row| waiting_since(row) }
    done = @rows.count { |row| row.blockers.empty? }
    layout_verdict(layout, stuck, done)
    layout_tiles(layout, stuck, done)
    stuck_table(layout, stuck)
  end

  def layout_verdict(layout, stuck, done)
    if stuck.empty?
      layout.verdict("All #{@rows.size} #{'investor'.pluralize(@rows.size)} are cleared to close.", tone: "good")
    else
      worst = stuck.map { |row| days_since(waiting_since(row)) }.max
      layout.verdict("#{done} of #{@rows.size} investors are onboarded; #{stuck.size} #{stuck.size == 1 ? 'is' : 'are'} holding up the close, the longest for #{worst} days.", tone: worst > setting(:stale_days) ? "bad" : "warn")
    end
  end

  def layout_tiles(layout, stuck, done)
    by_investor = stuck.count { |row| waiting_on(row) == "Investor" }
    layout.tile("Investors", JarvisReviewFormat.count(@rows.size), sub: "#{JarvisReviewFormat.money(@rows.sum(&:committed), @currency)} committed")
    layout.tile("Onboarded", "#{done} of #{@rows.size}", tone: stuck.empty? ? "good" : "warn")
    layout.tile("Waiting on investor", by_investor.to_s, tone: by_investor.positive? ? "warn" : "good")
    layout.tile("Waiting on fund team", (stuck.size - by_investor).to_s, tone: stuck.size > by_investor ? "warn" : "good")
    layout.tile("Oldest waiting", stuck.empty? ? "–" : "#{days_since(waiting_since(stuck.first))} days", tone: stuck.any? && days_since(waiting_since(stuck.first)) > setting(:stale_days) ? "bad" : "neutral")
  end

  def stuck_table(layout, stuck)
    return if stuck.empty?

    shown = stuck.first(JarvisReviewLayout::ROWS)
    rows = shown.map do |row|
      reasons = row.blockers.uniq.filter_map { |reason| REASONS[reason] }
      { cells: [row.investor, stage_of(row), JarvisReviewFormat.date(waiting_since(row)), waiting_on(row), reasons.join("; ")],
        link: "/capital_commitments/#{row.id}", tone: days_since(waiting_since(row)) > setting(:stale_days) ? "bad" : "warn" }
    end
    layout.table("Stuck investors", ["Investor", "Stage", "Waiting since", "Who acts", "Comment"], rows, total: stuck.size)
  end

  # Where the investor is in the onboarding: the furthest step they have reached
  def stage_of(row)
    kyc = row.kyc
    return "No KYC" if row.kyc_id.nil?
    return "KYC not visible" unless kyc
    return "KYC sent" if %w[link_sent draft_saved not_sent].include?(kyc.status) && !kyc.verified
    return "KYC verification" unless kyc.verified
    return "Signatures" if %i[pending dead none].include?(row.esign)

    "Final checks"
  end

  # ---- Checks -------------------------------------------------------------------------------------------------------------------

  def checks(rows, total)
    @total = @sheet.fact("Commitments in this fund", total)
    return @sheet.flag("medium", SECTIONS[0], "The fund has no commitments yet, so there is no onboarding to review.", [@total]) if total.zero?

    @rows = rows
    incomplete_flag
    no_kyc_flag
    hidden_kyc_flag
    kyc_flags
    aml_flag
    expiry_flags
    esign_flags
    stuck_flags
    uncleared_money_flag
    chase_flag
  end

  # Never negative: a future commitment date is not a wait
  def days_since(date) = [(@today - date).to_i, 0].max

  def people(count) = "#{count} #{'investor'.pluralize(count)}"

  def kycs_n(count) = "#{count} #{'KYC'.pluralize(count)}"

  # Names the first NAMED rows, each with a fact of its own, and appends "and N others" with the count as a fact
  # @return [Array<String>] fact ids
  def named(list, what, unit: "days", currency: nil)
    shown = list.first(named_limit)
    ids = shown.map { |row| @sheet.fact("#{row.investor}: #{what}", yield(row), unit: unit, currency: currency) }
    ids << @sheet.fact("Others not named (#{what})", list.size - shown.size) if list.size > shown.size
    ids
  end

  def names(list) = "#{list.first(named_limit).map(&:investor).join(', ')}#{" and #{list.size - named_limit} others" if list.size > named_limit}"

  def block(rows, reason) = rows.each { |row| row.blockers << reason }

  def kycs = @rows.select(&:kyc)

  # ONB-H1: commitments with onboarding not completed, and for how long. `onboarding_completed` is a manual tick; when no commitment of the
  # fund has it, the fund does not maintain it and "not completed" would be a false alarm on every LP, so say that instead (ONB-E5).
  def incomplete_flag
    unless @rows.any?(&:onboarded)
      @sheet.flag("low", SECTIONS[0], "Onboarding completed is not ticked on any of the #{@rows.size} commitments, so this fund does not keep that field up to date; " \
                                      "readiness below is judged from KYC, AML and signatures instead.", [@total], kind: "data", key: "onboarding_tick_unused")
      return
    end

    open = @rows.reject(&:onboarded).sort_by(&:since)
    return if open.empty?

    block(open, :onboarding)
    committed = @rows.sum(&:committed)
    facts = [@sheet.fact("Commitments with onboarding not completed", open.size), @total,
             @sheet.fact("Committed by investors not yet onboarded", open.sum(&:committed).to_f, unit: "currency", currency: @currency)]
    facts << @sheet.fact("Share of the fund's committed capital not yet onboarded", (open.sum(&:committed) / committed * 100).round(1).to_f, unit: "percent") if committed.positive?
    oldest = days_since(open.first.since)
    facts << @sheet.fact("Longest wait since the commitment was recorded", oldest, unit: "days")
    facts += named(open, "days since the commitment was recorded") { |row| days_since(row.since) }
    text = "#{open.size} of #{@rows.size} commitments #{open.size == 1 ? 'has' : 'have'} not completed onboarding; the longest has waited #{oldest} days. Named: #{names(open)}."
    @sheet.flag(oldest > setting(:stale_days) ? "high" : "medium", SECTIONS[0], text, facts, actions: actions_for(open), key: "onboarding_incomplete")
  end

  # ONB-H2: an LP with a commitment but no KYC linked at all
  def no_kyc_flag
    missing = @rows.select { |row| row.kyc_id.nil? }
    return if missing.empty?

    block(missing, :no_kyc)
    facts = [@total, @sheet.fact("Commitments with no KYC linked", missing.size), @sheet.fact("Committed with no KYC linked", missing.sum(&:committed).to_f, unit: "currency", currency: @currency)]
    facts += named(missing, "days since the commitment was recorded") { |row| days_since(row.since) }
    @sheet.flag("high", SECTIONS[1], "#{missing.size} of #{@rows.size} commitments #{missing.size == 1 ? 'has' : 'have'} no KYC linked, so there is nothing to verify. Named: #{names(missing)}.", facts,
                kind: "data", who: "investor", actions: [commitment_action(missing)].compact, key: "no_kyc")
  end

  # ONB-E6: a KYC is linked but the user's Pundit scope hides it; its KYC, AML and expiry could not be checked, and that is said, not skipped
  def hidden_kyc_flag
    hidden = @rows.select { |row| row.kyc_id && row.kyc.nil? }
    return if hidden.empty?

    facts = [@sheet.fact("Commitments whose KYC you cannot see", hidden.size), @total]
    @sheet.flag("medium", SECTIONS[1], "#{hidden.size} of #{@rows.size} commitments #{hidden.size == 1 ? 'points' : 'point'} to a KYC you cannot see, so its verification, AML and expiry were not checked.", facts, kind: "data", key: "kyc_hidden")
  end

  # ONB-H3: KYCs not verified, and whose move it is: not sent = the fund's (it has not sent the link), submitted = the fund's (to verify),
  # link sent / draft = the investor's
  def kyc_flags
    open = kycs.reject { |row| row.kyc.verified }
    block(open, :kyc_unverified)
    not_sent = open.select { |row| row.kyc.status == "not_sent" }
    waiting_on_fund = open.select { |row| row.kyc.status == "completed" }
    unverified_flag(not_sent, "waiting for the fund to send the KYC link", "fund", "kyc_link_not_sent", &:since)
    unverified_flag(waiting_on_fund, "submitted by the investor and waiting for the fund to verify", "fund", "kyc_to_verify") { |row| row.kyc.submitted || row.kyc.link_sent }
    unverified_flag(open - not_sent - waiting_on_fund, "not yet submitted by the investor", "investor", "kyc_not_submitted") { |row| row.kyc.link_sent }
    incomplete_docs_flags
  end

  # Missing KYC documents: on a KYC not yet verified it is a blocker (medium); on an already verified one it is usually legacy (low), kept apart
  def incomplete_docs_flags
    missing = kycs.reject { |row| row.kyc.docs }
    open, verified = missing.partition { |row| !row.kyc.verified }
    block(open, :kyc_docs)
    if open.any?
      facts = [@sheet.fact("Investors with required KYC documents missing", open.size), *named(open, "KYC documents complete", unit: "text") { "No" }]
      @sheet.flag("medium", SECTIONS[1], "#{people(open.size)} #{open.size == 1 ? 'has' : 'have'} not uploaded every required KYC document. Named: #{names(open)}.", facts,
                  kind: "data", who: "investor", actions: actions_for(open), key: "kyc_docs_missing")
    end
    return if verified.empty?

    facts = [@sheet.fact("Verified KYCs with required documents missing", verified.size), *named(verified, "verified KYC documents complete", unit: "text") { "No" }]
    @sheet.flag("low", SECTIONS[1], "#{kycs_n(verified.size)} already verified #{verified.size == 1 ? 'is' : 'are'} missing required documents, usually an older KYC. Named: #{names(verified)}.", facts,
                kind: "data", actions: actions_for(verified), key: "verified_kyc_docs_missing")
  end

  def unverified_flag(list, words, who, key)
    return if list.empty?

    list = list.sort_by { |row| yield(row) || @today }
    facts = [@sheet.fact("KYCs #{words}", list.size)]
    facts += named(list, "days waiting") { |row| yield(row) ? days_since(yield(row)) : 0 }
    text = "#{kycs_n(list.size)} #{list.size == 1 ? 'is' : 'are'} #{words}; the #{who} has to act. Named: #{names(list)}."
    oldest = yield(list.first)
    @sheet.flag(oldest && days_since(oldest) > setting(:stuck_days) ? "medium" : "low", SECTIONS[1], text, facts, who: who, actions: actions_for(list), key: key)
  end

  # ONB-H4: AML not cleared. A possible match needs a person; a verified KYC with no AML result is a compliance gap (medium); an unverified
  # one not yet screened is lower.
  def aml_flag
    match = kycs.select { |row| row.kyc.aml.present? && row.kyc.aml != AML_CLEAR }
    block(match, :aml)
    if match.any?
      facts = [@sheet.fact("KYCs with an AML result that is not cleared", match.size), *named(match, "AML result", unit: "text") { |row| row.kyc.aml.humanize }]
      note = match.all? { |row| row.kyc.aml == "potential_match" } ? " (a possible match)" : ""
      @sheet.flag("high", SECTIONS[1], "#{kycs_n(match.size)} #{match.size == 1 ? 'has' : 'have'} an AML result that is not cleared#{note}. Named: #{names(match)}.", facts, actions: actions_for(match), key: "aml_not_cleared")
    end
    unchecked = kycs.select { |row| row.kyc.aml.blank? }
    gap, early = unchecked.partition { |row| row.kyc.verified }
    block(gap, :aml_unscreened)
    if gap.any?
      facts = [@sheet.fact("Verified KYCs with no AML result", gap.size), *named(gap, "KYC verified, AML result", unit: "text") { "None" }]
      @sheet.flag("medium", SECTIONS[1], "#{kycs_n(gap.size)} verified without any AML result recorded. Named: #{names(gap)}.", facts, kind: "data", actions: actions_for(gap), key: "aml_missing_verified")
    end
    return if early.empty?

    @sheet.flag("low", SECTIONS[1], "#{kycs_n(early.size)} #{early.size == 1 ? 'has' : 'have'} no AML result recorded yet.", [@sheet.fact("KYCs with no AML result", early.size)], kind: "data", actions: actions_for(early), key: "aml_missing")
  end

  # ONB-E2: KYC expired or expiring within EXPIRY_DAYS
  def expiry_flags
    with_expiry = kycs.select { |row| row.kyc.expiry }
    expired = with_expiry.select { |row| row.kyc.expiry < @today }.sort_by { |row| row.kyc.expiry }
    soon = with_expiry.select { |row| row.kyc.expiry.between?(@today, @today + setting(:kyc_expiry_days)) }.sort_by { |row| row.kyc.expiry }
    block(expired, :kyc_expired)
    if expired.any?
      facts = [@sheet.fact("KYCs already expired", expired.size), *named(expired, "days since the KYC expired") { |row| days_since(row.kyc.expiry) }]
      @sheet.flag("high", SECTIONS[1], "#{kycs_n(expired.size)} #{expired.size == 1 ? 'has' : 'have'} expired. Named: #{names(expired)}.", facts, who: "investor", actions: actions_for(expired), key: "kyc_expired")
    end
    return if soon.empty?

    facts = [@sheet.fact("KYCs expiring within #{setting(:kyc_expiry_days)} days", soon.size), *named(soon, "days until the KYC expires") { |row| (row.kyc.expiry - @today).to_i }]
    @sheet.flag("medium", SECTIONS[1], "#{kycs_n(soon.size)} #{soon.size == 1 ? 'expires' : 'expire'} within #{setting(:kyc_expiry_days)} days. Named: #{names(soon)}.", facts, who: "investor", actions: actions_for(soon), key: "kyc_expiring")
  end

  # ONB-H5: commitment documents out for e-signature and not completed (aged from sent_for_esign_date); ONB-X3: a request that failed, expired
  # or was cancelled and was never replaced or completed; ONB-E7: commitments with no document at all (housekeeping)
  def esign_flags
    pending = @rows.select { |row| row.esign == :pending }.sort_by(&:esign_since)
    block(pending, :unsigned)
    if pending.any?
      old = pending.count { |row| days_since(row.esign_since) > setting(:stale_days) }
      facts = [@total, @sheet.fact("Commitments whose documents are not signed", pending.size),
               @sheet.fact("Committed with documents unsigned", pending.sum(&:committed).to_f, unit: "currency", currency: @currency)]
      facts += named(pending, "days since sent for e-signature") { |row| days_since(row.esign_since) }
      @sheet.flag(old.positive? ? "high" : "medium", SECTIONS[2], "#{pending.size} of #{@rows.size} commitments #{pending.size == 1 ? 'needs' : 'need'} e-signed documents that are not signed yet. Named: #{names(pending)}.", facts, who: "investor", actions: [commitment_action(pending)].compact, key: "esign_pending")
    end
    dead = @rows.select { |row| row.esign == :dead }
    if dead.any?
      block(dead, :unsigned)
      @sheet.flag("high", SECTIONS[2], "#{dead.size} #{'commitment'.pluralize(dead.size)} #{dead.size == 1 ? 'has' : 'have'} a document whose e-signature request failed, expired or was cancelled, so it must be sent again. Named: #{names(dead)}.",
                  [@sheet.fact("Commitments with a dead e-signature request", dead.size), *named(dead, "days since the dead request was sent") { |row| days_since(row.esign_since) }],
                  actions: [commitment_action(dead)].compact, key: "esign_dead")
    end
    none = @rows.select { |row| row.esign == :none }
    return if none.empty?

    @sheet.flag("low", SECTIONS[2], "#{none.size} of #{@rows.size} commitments #{none.size == 1 ? 'has' : 'have'} no document at all, so no agreement has been generated or sent. Named: #{names(none)}.",
                [@total, @sheet.fact("Commitments with no document", none.size), *named(none, "days since the commitment was recorded") { |row| days_since(row.since) }],
                kind: "data", actions: [commitment_action(none)].compact, key: "no_agreement")
  end

  # ONB-E3: a KYC link sent, or a form saved, with no submission for more than STUCK_DAYS. Its reminder state is the point; the same LPs
  # also appear in the "not yet submitted" flag above, which says whose move it is, this one says whether a reminder was tried.
  def stuck_flags
    stuck = kycs.select { |row| %w[link_sent draft_saved].include?(row.kyc.status) && row.kyc.link_sent && days_since(row.kyc.link_sent) > setting(:stuck_days) }
                .sort_by { |row| row.kyc.link_sent }
    return if stuck.empty?

    reminded = stuck.count { |row| row.kyc.reminded }
    facts = [@sheet.fact("Investors stuck on the KYC form for more than #{setting(:stuck_days)} days", stuck.size), @sheet.fact("Of those, reminded already", reminded),
             *named(stuck, "days since the KYC link was sent") { |row| days_since(row.kyc.link_sent) }]
    text = "#{people(stuck.size)} #{stuck.size == 1 ? 'has' : 'have'} not submitted their KYC more than #{setting(:stuck_days)} days after the link was sent; #{reminded} of them #{reminded == 1 ? 'has' : 'have'} had a reminder. " \
           "Named: #{names(stuck)}."
    @sheet.flag(reminded < stuck.size ? "medium" : "high", SECTIONS[3], text, facts, who: "investor", actions: actions_for(stuck), key: "kyc_form_stuck")
  end

  # ONB-E8: money called from investors who are not cleared (no KYC, unverified, expired or an AML result not clear): approved calls only,
  # summed in SQL. Called counts approved calls' remittances; collected is verified receipts only.
  def uncleared_money_flag
    uncleared = @rows.select { |row| row.blockers.intersect?(%i[no_kyc kyc_unverified kyc_expired aml]) }
    return if uncleared.empty?

    sums = Pundit.policy_scope(@user, ::CapitalRemittance).joins(:capital_call).where(capital_calls: { approved: true }, capital_commitment_id: uncleared.map(&:id))
                 .group(:capital_commitment_id).pluck(:capital_commitment_id, Arel.sql("SUM(capital_remittances.call_amount_cents)"), Arel.sql("SUM(capital_remittances.collected_amount_cents)"))
    called_by = sums.to_h { |id, called, collected| [id, [called.to_d / 100, collected.to_d / 100]] }
    hit = uncleared.select { |row| called_by.dig(row.id, 0).to_d.positive? }.sort_by { |row| -called_by[row.id][0] }
    return if hit.empty?

    called = hit.sum { |row| called_by[row.id][0] }
    collected = hit.sum { |row| called_by[row.id][1] }
    facts = [@sheet.fact("Investors not cleared who have been called", hit.size),
             @sheet.fact("Called from them on approved calls", called.to_f, unit: "currency", currency: @currency),
             @sheet.fact("Collected from them (verified)", collected.to_f, unit: "currency", currency: @currency),
             *named(hit, "called on approved calls", unit: "currency", currency: @currency) { |row| called_by[row.id][0].to_f }]
    @sheet.flag("high", SECTIONS[1], "#{people(hit.size)} with a KYC that is missing, unverified, expired or with an AML result not cleared #{hit.size == 1 ? 'has' : 'have'} been called money on approved calls. Named: #{names(hit)}.", facts, actions: actions_for(hit), key: "called_not_cleared")
  end

  # ONB-H6: investors with two or more real blockers (everything but the manual "onboarding completed" tick): the chase list, worst first
  def chase_flag
    many = @rows.select { |row| (row.blockers.uniq - [:onboarding]).size > 1 }.sort_by { |row| [-(row.blockers.uniq - [:onboarding]).size, -row.committed] }
    return if many.empty?

    facts = [@sheet.fact("Investors with more than one thing outstanding", many.size),
             @sheet.fact("Committed by those investors", many.sum(&:committed).to_f, unit: "currency", currency: @currency)]
    facts += named(many, "things outstanding", unit: "count") { |row| (row.blockers.uniq - [:onboarding]).size }
    @sheet.flag("medium", SECTIONS[3], "#{people(many.size)} #{many.size == 1 ? 'has' : 'have'} more than one thing outstanding before they are fully onboarded. Named: #{names(many)}.", facts, actions: actions_for(many), key: "chase_list")
  end
end
