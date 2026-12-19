# frozen_string_literal: true

# The pack for "who is blocking the close of Fund II?" (reviews design §3.7, rule ids ONB-*). The id is the fund's. Pure Ruby over what the
# onboarding wizard leaves behind: each commitment (onboarding_completed, esign_required / esign_completed, investor_kyc_id), the KYC it points
# to (verified, expiry, docs, submission status, AML) and the documents sent for e-signature on the commitment.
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
  SECTIONS = ["Where onboarding stands", "KYC and AML", "Documents and signatures", "Who to chase"].freeze
  LIST_LIMIT = 500
  NAMED = 6
  # Onboarding incomplete for longer than this is "high"; a KYC link or submission waiting longer than STUCK_DAYS is "stuck"
  STALE_DAYS = 30
  STUCK_DAYS = 14
  EXPIRY_DAYS = 60
  # AML values the application stores (InvestorKyc::AML_STATUSES): no_match is clear, potential_match needs a person
  AML_CLEAR = "no_match"
  ESIGN_BAD = %w[failed expired cancelled voided].freeze
  READ_ERROR = "The fund's commitments could not be read, so nothing about onboarding was checked."

  Row = Struct.new(:id, :investor, :committed, :since, :onboarded, :esign_open, :kyc_id, :kyc, :blockers, keyword_init: true)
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
      @sheet.flag("high", SECTIONS[0], READ_ERROR, [@sheet.fact("Commitments read", 0)])
    end
    JarvisReviewPack::Pack.new(kind: "fund_onboarding", id: @fund.id, subject: "investor onboarding of #{@fund.name}", as_of: @today,
                               sections: SECTIONS, facts: @sheet.facts, flags: @sheet.ordered_flags)
  end

  private

  # ---- Reading ------------------------------------------------------------------------------------------------------------------

  def commitments = Pundit.policy_scope(@user, ::CapitalCommitment).where(fund_id: @fund.id)

  # @return [Array(Array<Row>, Integer), nil]
  def read_rows
    total = commitments.count
    list = commitments.order(:investor_name).limit(LIST_LIMIT)
                      .pluck(:id, :investor_name, :committed_amount_cents, :commitment_date, :created_at, :onboarding_completed, :esign_required, :esign_completed, :investor_kyc_id)
    rows = list.map do |id, name, cents, date, created, done, esign_required, esign_done, kyc_id|
      Row.new(id: id, investor: name.to_s, committed: (cents.to_d / 100).round(2), since: date || created.to_date, onboarded: done == true,
              esign_open: esign_required == true && esign_done != true, kyc_id: kyc_id, blockers: [])
    end
    [rows, total]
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

  # Documents sent for e-signature on a commitment whose provider says failed / expired / cancelled / voided: the LP cannot sign what is dead
  def attach_esign(rows)
    @dead_docs = Pundit.policy_scope(@user, ::Document).where(owner_type: "CapitalCommitment", owner_id: rows.map(&:id), sent_for_esign: true)
                       .where(esign_status: ESIGN_BAD).distinct.pluck(:owner_id)
  end

  # ---- Checks -------------------------------------------------------------------------------------------------------------------

  def checks(rows, total)
    @total = @sheet.fact("Commitments in this fund", total)
    read = @sheet.fact("Commitments read for this review", rows.size)
    @sheet.flag("low", SECTIONS[0], "Only #{rows.size} of #{total} commitments were read; every figure below covers those #{rows.size}.", [read, @total]) if rows.size < total
    return @sheet.flag("medium", SECTIONS[0], "The fund has no commitments yet, so there is no onboarding to review.", [@total]) if total.zero?

    @rows = rows
    incomplete_flag
    no_kyc_flag
    kyc_flags
    aml_flag
    expiry_flags
    esign_flags
    stuck_flags
    chase_flag
  end

  def days_since(date) = (@today - date).to_i

  def people(count) = "#{count} #{'investor'.pluralize(count)}"

  def kycs_n(count) = "#{count} #{'KYC'.pluralize(count)}"

  # Names the first NAMED rows, each with a fact of its own, and appends "and N others" with the count as a fact
  # @return [Array<String>] fact ids
  def named(list, what, unit: "days")
    shown = list.first(NAMED)
    ids = shown.map { |row| @sheet.fact("#{row.investor}: #{what}", yield(row), unit: unit) }
    ids << @sheet.fact("Others not named (#{what})", list.size - shown.size) if list.size > shown.size
    ids
  end

  def names(list) = "#{list.first(NAMED).map(&:investor).join(', ')}#{" and #{list.size - NAMED} others" if list.size > NAMED}"

  def block(rows, reason) = rows.each { |row| row.blockers << reason }

  # ONB-H1 / ONB-E1: commitments with onboarding not completed, and for how long
  def incomplete_flag
    open = @rows.reject(&:onboarded).sort_by(&:since)
    return if open.empty?

    block(open, :onboarding)
    committed = @rows.sum(&:committed)
    facts = [@sheet.fact("Commitments with onboarding not completed", open.size), @total,
             @sheet.fact("Committed by investors not yet onboarded", open.sum(&:committed).to_f, unit: "currency", currency: @currency)]
    facts << @sheet.fact("Share of the committed capital not yet onboarded", (open.sum(&:committed) / committed * 100).round(1).to_f, unit: "percent") if committed.positive?
    oldest = days_since(open.first.since)
    facts << @sheet.fact("Longest wait since the commitment was recorded", oldest, unit: "days")
    facts += named(open, "days since the commitment was recorded") { |row| days_since(row.since) }
    text = "#{open.size} of #{@rows.size} commitments #{open.size == 1 ? 'has' : 'have'} not completed onboarding; the longest has waited #{oldest} days. Named: #{names(open)}."
    @sheet.flag(oldest > STALE_DAYS ? "high" : "medium", SECTIONS[0], text, facts)
  end

  # ONB-H2: an LP with a commitment but no KYC linked at all
  def no_kyc_flag
    missing = @rows.select { |row| row.kyc_id.nil? }
    return if missing.empty?

    block(missing, :no_kyc)
    facts = [@total, @sheet.fact("Commitments with no KYC linked", missing.size), @sheet.fact("Committed with no KYC linked", missing.sum(&:committed).to_f, unit: "currency", currency: @currency)]
    facts += named(missing, "days since the commitment was recorded") { |row| days_since(row.since) }
    @sheet.flag("high", SECTIONS[1], "#{missing.size} of #{@rows.size} commitments #{missing.size == 1 ? 'has' : 'have'} no KYC linked, so there is nothing to verify. Named: #{names(missing)}.", facts)
  end

  def kycs = @rows.select(&:kyc)

  # ONB-H3: KYCs not verified, and whose move it is
  def kyc_flags
    open = kycs.reject { |row| row.kyc.verified }
    block(open, :kyc_unverified)
    waiting_on_fund = open.select { |row| row.kyc.status == "completed" }
    unverified_flag(waiting_on_fund, "submitted by the investor and waiting for the fund to verify", "fund") { |row| row.kyc.submitted }
    unverified_flag(open - waiting_on_fund, "not yet submitted by the investor", "investor") { |row| row.kyc.link_sent }
    incomplete_docs = kycs.reject { |row| row.kyc.docs }
    return if incomplete_docs.empty?

    facts = [@sheet.fact("Investors with required KYC documents missing", incomplete_docs.size), *named(incomplete_docs, "KYC documents complete", unit: "text") { "No" }]
    @sheet.flag("medium", SECTIONS[1], "#{people(incomplete_docs.size)} #{incomplete_docs.size == 1 ? 'has' : 'have'} not uploaded every required KYC document. " \
                                       "Named: #{names(incomplete_docs)}.", facts)
  end

  def unverified_flag(list, words, who)
    return if list.empty?

    list = list.sort_by { |row| yield(row) || @today }
    facts = [@sheet.fact("KYCs #{words}", list.size)]
    facts += named(list, "days waiting") { |row| yield(row) ? days_since(yield(row)) : 0 }
    text = "#{kycs_n(list.size)} #{list.size == 1 ? 'is' : 'are'} #{words}; the #{who} has to act. Named: #{names(list)}."
    oldest = yield(list.first)
    @sheet.flag(oldest && days_since(oldest) > STUCK_DAYS ? "medium" : "low", SECTIONS[1], text, facts)
  end

  # ONB-H4: AML not cleared. A possible match needs a person; a KYC never checked is lower.
  def aml_flag
    match = kycs.select { |row| row.kyc.aml.present? && row.kyc.aml != AML_CLEAR }
    unchecked = kycs.select { |row| row.kyc.aml.blank? }
    block(match, :aml)
    if match.any?
      facts = [@sheet.fact("KYCs with an AML result that is not cleared", match.size), *named(match, "AML result", unit: "text") { |row| row.kyc.aml.humanize }]
      @sheet.flag("high", SECTIONS[1], "#{kycs_n(match.size)} #{match.size == 1 ? 'has' : 'have'} an AML result that is not cleared (a possible match). Named: #{names(match)}.", facts)
    end
    return if unchecked.empty?

    @sheet.flag("low", SECTIONS[1], "#{kycs_n(unchecked.size)} #{unchecked.size == 1 ? 'has' : 'have'} no AML result recorded yet.", [@sheet.fact("KYCs with no AML result", unchecked.size)])
  end

  # ONB-E2: KYC expired or expiring within EXPIRY_DAYS
  def expiry_flags
    with_expiry = kycs.select { |row| row.kyc.expiry }
    expired = with_expiry.select { |row| row.kyc.expiry < @today }.sort_by { |row| row.kyc.expiry }
    soon = with_expiry.select { |row| row.kyc.expiry.between?(@today, @today + EXPIRY_DAYS) }.sort_by { |row| row.kyc.expiry }
    block(expired, :kyc_expired)
    if expired.any?
      facts = [@sheet.fact("KYCs already expired", expired.size), *named(expired, "days since the KYC expired") { |row| days_since(row.kyc.expiry) }]
      @sheet.flag("high", SECTIONS[1], "#{kycs_n(expired.size)} #{expired.size == 1 ? 'has' : 'have'} expired. Named: #{names(expired)}.", facts)
    end
    return if soon.empty?

    facts = [@sheet.fact("KYCs expiring within #{EXPIRY_DAYS} days", soon.size), *named(soon, "days until the KYC expires") { |row| (row.kyc.expiry - @today).to_i }]
    @sheet.flag("medium", SECTIONS[1], "#{kycs_n(soon.size)} #{soon.size == 1 ? 'expires' : 'expire'} within #{EXPIRY_DAYS} days. Named: #{names(soon)}.", facts)
  end

  # ONB-H5: commitments whose documents are not e-signed; ONB-X1: documents whose e-signature request failed or expired
  def esign_flags
    unsigned = @rows.select(&:esign_open)
    block(unsigned, :unsigned)
    if unsigned.any?
      old = unsigned.count { |row| days_since(row.since) > STALE_DAYS }
      facts = [@total, @sheet.fact("Commitments whose documents are not signed", unsigned.size),
               @sheet.fact("Committed with documents unsigned", unsigned.sum(&:committed).to_f, unit: "currency", currency: @currency)]
      facts += named(unsigned.sort_by(&:since), "days since the commitment was recorded") { |row| days_since(row.since) }
      @sheet.flag(old.positive? ? "high" : "medium", SECTIONS[2], "#{unsigned.size} of #{@rows.size} commitments #{unsigned.size == 1 ? 'needs' : 'need'} e-signed documents that are not signed yet. Named: #{names(unsigned)}.", facts)
    end
    dead = @rows.select { |row| @dead_docs.include?(row.id) }
    return if dead.empty?

    block(dead, :unsigned)
    @sheet.flag("high", SECTIONS[2], "#{dead.size} #{'commitment'.pluralize(dead.size)} #{dead.size == 1 ? 'has' : 'have'} a document whose e-signature request failed, expired or was cancelled, so it must be sent again. Named: #{names(dead)}.",
                [@sheet.fact("Commitments with a dead e-signature request", dead.size)])
  end

  # ONB-E3: a KYC link sent, or a form saved, with no submission for more than STUCK_DAYS: the same step for a long time
  def stuck_flags
    stuck = kycs.select { |row| %w[link_sent draft_saved].include?(row.kyc.status) && row.kyc.link_sent && days_since(row.kyc.link_sent) > STUCK_DAYS }
                .sort_by { |row| row.kyc.link_sent }
    return if stuck.empty?

    reminded = stuck.count { |row| row.kyc.reminded }
    facts = [@sheet.fact("Investors stuck on the KYC form for more than #{STUCK_DAYS} days", stuck.size), @sheet.fact("Of those, reminded already", reminded),
             *named(stuck, "days since the KYC link was sent") { |row| days_since(row.kyc.link_sent) }]
    text = "#{people(stuck.size)} #{stuck.size == 1 ? 'has' : 'have'} not submitted their KYC more than #{STUCK_DAYS} days after the link was sent; #{reminded} of them #{reminded == 1 ? 'has' : 'have'} had a reminder. " \
           "Named: #{names(stuck)}."
    @sheet.flag(reminded < stuck.size ? "medium" : "high", SECTIONS[3], text, facts)
  end

  # ONB-H6: investors with more than one thing open: the chase list, worst first
  def chase_flag
    many = @rows.select { |row| row.blockers.uniq.size > 1 }.sort_by { |row| [-row.blockers.uniq.size, -row.committed] }
    return if many.empty?

    facts = [@sheet.fact("Investors with more than one thing outstanding", many.size),
             @sheet.fact("Committed by those investors", many.sum(&:committed).to_f, unit: "currency", currency: @currency)]
    facts += named(many, "things outstanding", unit: "count") { |row| row.blockers.uniq.size }
    @sheet.flag("medium", SECTIONS[3], "#{people(many.size)} #{many.size == 1 ? 'has' : 'have'} more than one thing outstanding before they are fully onboarded. Named: #{names(many)}.", facts)
  end
end
