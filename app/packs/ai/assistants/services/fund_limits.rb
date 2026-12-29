# frozen_string_literal: true

# Is each fund inside its limits? The latest compliance result of every check, with the figure, the limit and what is being done about a
# breach (check_fund_limits).
#
# Why it exists (Dec 27, 2026): "can Fund I put more into Kirana?" and "is that a regulatory breach?" are answered on the fund's Compliance tab,
# and no lookup read it: the model could only divide cost by commitments itself, which is not the figure the limit is tested on.
#
# Nothing is tested here. The rows are the stored results the screen shows (ComplianceDashboard's rule: the latest result of each check that was
# not superseded), so a purchase made after the last run is not in them: as_at says which day they are from.
#
# What `figure` means depends on the kind of check, and is put in words so that nobody reads a count as a percentage:
#   a limit              the figure tested ("14.54%"), with the company it is about
#   a signed document    how many investments have a problem (Fund I: 3 of 11)
#   document contents    how many still need a look. That mixes a breach (more invested than approved) with papers nobody has read yet, so the
#                        two are counted apart: Fund I's 4 is 1 breach and 3 unread, not 4 breaches
class FundLimits
  OUTCOMES = { "breach" => "breach", "warning" => "warning", "needs_review" => "needs a person to look", "could_not_check" => "could not be checked", "pass" => "pass" }.freeze
  # Worst first; what could not be checked comes before what passed, because it is not a pass
  ORDER = OUTCOMES.keys.freeze
  # A list of papers longer than this is for the screen
  MAX_NAMED = 5
  REASON_LENGTH = 200

  # @param user [User]
  # @param fund_ids [Array<Integer>, nil] only these funds
  # @param only_problems [Boolean] leave out the checks that passed
  def initialize(user:, fund_ids: nil, only_problems: false)
    @user = user
    @fund_ids = Array(fund_ids).compact_blank.map(&:to_i).uniq
    @only_problems = ActiveModel::Type::Boolean.new.cast(only_problems)
  end

  # @return [Array<Hash>, Hash] a row for each check of each fund, or { error: }
  def call
    # The Compliance screens' own rule (ComplianceBasePolicy): the firm's staff with Compliance access. Never an investor or an advisor
    return { error: "Compliance is not open to this user, so the fund limits cannot be shown." } unless ComplianceAccess.viewer?(@user)

    load_funds
    unknown = @fund_ids - @funds.keys
    return { error: "No such fund, or it is not one you can see: id #{unknown.join(', ')}." } if unknown.any?
    return { error: "There is no fund you can see." } if @funds.empty?

    load_results
    @funds.keys.flat_map { |id| rows_of(id) }
  end

  private

  # ComplianceAccess's fund list, then the packs, results and register items through their own policies: six reads, however many funds
  def load_funds
    scope = Fund.where(id: ComplianceAccess.fund_ids(@user))
    scope = scope.where(id: @fund_ids) if @fund_ids.any?
    @funds = scope.unscope(:order).order(:name).pluck(:id, :name).to_h
  end

  def load_results
    @packs = Pundit.policy_scope(@user, FundCompliancePack).active.where(fund_id: @funds.keys).includes(:compliance_pack, :compliance_pack_version).order(:id).to_a
    latest = ComplianceResult.where(fund_compliance_pack_id: @packs.map(&:id), superseded_reason: nil).group(:fund_compliance_pack_id, :check_key).maximum(:id).values
    @results = Pundit.policy_scope(@user, ComplianceResult).where(id: latest).includes(:compliance_run).order(:id).to_a.group_by(&:fund_compliance_pack_id)
    @items = Pundit.policy_scope(@user, ComplianceRegisterItem).open_items.where(fund_compliance_pack_id: @packs.map(&:id)).includes(:assignee).index_by { |item| [item.fund_compliance_pack_id, item.check_key] }
    # The latest explanation sent for each open item: what the firm itself says about the breach
    @explanations = ComplianceRequest.where(entity_id: @user.entity_id, target_type: "ComplianceRegisterItem", target_id: @items.values.map(&:id), kind: "explanation")
                                     .order(:id).index_by(&:target_id)
    # ComplianceRun.last_success_for, in one read for all the funds
    @finished = ComplianceRun.succeeded.where(entity_id: @user.entity_id, fund_id: @funds.keys).group(:fund_id).maximum(:finished_at)
  end

  def rows_of(fund_id)
    packs = @packs.select { |pack| pack.fund_id == fund_id }
    # Silence about a fund would read as "inside its limits"
    return [unchecked(fund_id, "No compliance rules are attached to this fund, so nothing is checked: that is not the same as passing.")] if packs.empty?

    results = packs.flat_map { |pack| @results.fetch(pack.id, []).map { |result| [pack, result] } }
    return [unchecked(fund_id, "Rules are attached to this fund, but no check has run yet.")] if results.empty?

    # One pack that has run says nothing for another that has not
    waiting = packs.reject { |pack| @results.key?(pack.id) }.map { |pack| unchecked(fund_id, "#{pack.pack_name} is attached to this fund, but no check of it has run yet.") }

    if @only_problems
      results = results.reject { |_pack, result| result.outcome == "pass" }
      return [blank.merge(fund: @funds[fund_id], result: "pass", note: "Every check that has run on this fund passed.", view_link: "/funds/#{fund_id}"), *waiting] if results.empty?
    end
    results.sort_by { |pack, result| [ORDER.index(result.outcome), pack.id, result.id] }.map { |pack, result| row(pack, result) } + waiting
  end

  def row(pack, result)
    working = result.working_hash
    item = @items[[pack.id, result.check_key]]
    { fund: @funds[pack.fund_id], check: working["check_name"] || result.check_key.humanize, result: OUTCOMES.fetch(result.outcome), figure: figure(result, working), limit: limit(result, working),
      about: working["largest"], kind_of_rule: kind_of_rule(pack.compliance_pack), rule_from: [pack.pack_name, working["citation"]].compact_blank.join(", "), detail: detail(result, working),
      worked_out: worked_out(working), room_or_excess: room(working), **item_columns(item), checked_on: result.run_date&.iso8601, note: note(pack, result), view_link: "/funds/#{pack.fund_id}" }
  end

  # "Would selling some fix it?" The limit adds up what was ever bought, and a company sold completely is the proof
  def sales_note(fund_id)
    gone = PortfolioInvestment.where(entity_id: @user.entity_id, fund_id:).unscope(:order).group(:portfolio_company_id)
                              .having("SUM(quantity) <= 0").pluck(:portfolio_company_id, Arel.sql("SUM(CASE WHEN quantity > 0 THEN amount_cents ELSE 0 END)")).reject { |_, cents| cents.to_d.zero? }
    names = Investor.where(id: gone.map(&:first)).pluck(:id, :investor_name).to_h
    sold = gone.sort_by { |_, cents| -cents }.first(2).map { |id, cents| "#{names[id]} was sold completely and still counts for #{ComplianceFormat.amount_cr(cents.to_d / 100, currency_of(fund_id))}" }
    ["Selling does not bring this down: the limit counts every purchase ever made and takes no sale off.", ("#{sold.join('; ')}." if sold.any?)].compact.join(" ")
  end

  # The check's figure is the cost of purchases by company (CompanyLimitRoom reads it the same way)
  def counts_every_purchase?(pack, result)
    version = pack.compliance_pack_version
    check = version&.checks.to_a.detect { |row| row["key"] == result.check_key } || {}
    part = Array(check["figure"])[1]
    measure = version&.measures.to_a.detect { |row| row["key"] == part } || {}
    measure.values_at("source", "op", "group_by") == %w[portfolio_investments sum investee]
  end

  # "All 12 meet the limit" leaves out the one that only just does
  def nearest_note(pack, result)
    version = pack.compliance_pack_version
    check = version&.checks.to_a.detect { |row| row["key"] == result.check_key }
    return unless check && check["figure"].is_a?(String) && result.limit_value

    context = ComplianceMeasureQuery.context(fund: Fund.find(pack.fund_id), as_of: result.run_date, setup: ComplianceFunds.new(@user, pack.fund_id).setup, version:)
    groups = ComplianceMeasureQuery.new(context).evaluate(check["figure"]).groups
    return if groups.blank?

    id, value = groups.min_by { |_, amount| (amount - result.limit_value).abs }
    name = Investor.find_by(id:, entity_id: @user.entity_id)&.investor_name
    "Nearest to the limit: #{name}, #{ComplianceFormat.amount_cr(value, currency_of(pack.fund_id))}." if name
  rescue ComplianceMeasureQuery::MissingInput
    nil
  end

  def currency_of(fund_id) = (@currencies ||= Fund.where(id: @funds.keys).pluck(:id, :currency).to_h)[fund_id].presence || "INR"

  # What a first check would look at, for a fund nobody has checked: shares of cost, and of the last approved value where the fund has one
  def not_checked_facts(fund_id)
    costs = PortfolioInvestment.where(entity_id: @user.entity_id, fund_id:).where("quantity > 0").unscope(:order).group(:portfolio_company_id).sum(:net_amount_cents).select { |_, cents| cents.to_d.positive? }
    return if costs.empty?

    day = FundNav.where(fund_id:, status: "approved").maximum(:nav_date)
    value = day ? FundNav.where(fund_id:, status: "approved", nav_date: day).sum(:nav_cents) : Fund.where(id: fund_id).pick(:committed_amount_cents)
    whole = day ? "its value of #{ComplianceFormat.amount_cr(value.to_d / 100, currency_of(fund_id))} on #{I18n.l(day)}" : "its commitments"
    names = Investor.where(id: costs.keys).pluck(:id, :investor_name).to_h
    largest = costs.sort_by { |_, cents| -cents }.first(MAX_NAMED).map do |id, cents|
      "#{names[id]} #{ComplianceFormat.amount_cr(cents.to_d / 100, currency_of(fund_id))}#{" (#{(cents.to_d * 100 / value).round(1).to_f}%)" if value.to_d.positive?}"
    end
    "Not a check, only the figures one would read: the cost of each company against #{whole}: #{largest.join('; ')}. #{company_limit_words(fund_id)}"
  end

  # An open-ended fund in India is a Category III one (SEBI lets no other category be open-ended), so for it only one of the two limits is right
  def company_limit_words(fund_id)
    return "The usual regulator's limit on one company is 25%, or 10% for a Category III fund: which this fund is, is not recorded" unless Fund.find_by(id: fund_id)&.evergreen?

    "An open-ended fund in India is a Category III fund, where the regulator's limit on one company is 10%, not 25%: say that a company above 10% is likely a breach, and that it needs a check. " \
      "That regulator also asks for a commitment by the sponsor, and #{sponsor_commitment?(fund_id) ? 'one is' : 'none is'} recorded"
  end

  def sponsor_commitment?(fund_id)
    classes = FundUnitSetting.where(fund_id:, gp_units: true).unscope(:order).distinct.pluck(:name)
    classes.any? && CapitalCommitment.exists?(fund_id:, unit_type: classes)
  end

  def unchecked(fund_id, why) = blank.merge(fund: @funds[fund_id], result: "not checked", note: [why, not_checked_facts(fund_id)].compact.join(" "), view_link: "/funds/#{fund_id}")

  def blank = %i[fund check result figure limit about kind_of_rule rule_from detail worked_out room_or_excess status assigned_to opened_on fix_by overdue explanation checked_on note view_link].index_with(nil)

  # A pack with no firm of its own is one CapHive keeps for a regulator (CompliancePack.caphive); the rest are entered by the firm
  def kind_of_rule(pack) = pack.entity_id.nil? ? "regulation (#{pack.regime})" : "the firm's own rule (#{pack.regime}), not a regulation"

  def counted?(working) = working.key?("checked")

  def figure(result, working)
    return if result.figure.nil?
    return content_words(working) if working["document_input"]
    return "#{result.figure.to_i} of #{working['checked']} #{nouns(working).last} with a problem" if counted?(working)
    # Checked investor by investor: the figure is the smallest or largest, or a count when some fail. The verdict says it
    return if working.key?("failing_groups")

    ComplianceFormat.by_unit(working["unit"] == "pct" ? result.figure / 100 : result.figure, working["unit"], working["currency"].presence || "INR")
  end

  # What the check looked at: investments, commitments, payments... (one, many)
  def nouns(working) = ComplianceFormat::RECORD_NOUNS.fetch(working["source"].to_s, %w[record records])

  # "4" on the screen is what still needs a look: a failure and a paper that settles nothing yet are not the same thing
  def content_words(working)
    records = working["failing_records"].to_a
    # Only some are listed on a long one, so its own count is given
    many = nouns(working).last
    return "#{working['failing_count']} of #{working['checked']} #{many} to look at" if records.size < working["failing_count"].to_i
    return "0 of #{working['checked']} #{many} with a problem" if records.empty?

    # A check can be set to warn instead of fail: both are a problem found. What the problem is, each record says for itself
    open, failed = records.partition { |record| record["outcome"] == "needs_review" }
    [("#{failed.size} of #{working['checked']} #{many} with a problem" if failed.any?), ("#{open.size} not settled yet: a person has to look at the paper" if open.any?)].compact.join("; ")
  end

  def limit(result, working)
    return if result.limit_value.nil?
    return "none allowed" if counted?(working)

    ComplianceFormat.limit(result.limit_value, working["unit"], working["currency"].presence || "INR")
  end

  # In the check's own words, or the papers one by one
  def detail(result, working)
    records = working["failing_records"].to_a
    return working["message"] if result.outcome == "could_not_check"
    return working["verdict"] if records.empty?

    # Some checks are of an investor, not of a dated record: those have no date
    named = records.first(MAX_NAMED).map { |record| "#{[record['label'], day(record['date'])].compact.join(', ')}: #{problem(record, working)}" }
    left = [working["failing_count"].to_i, records.size].max - named.size
    [*named, ("and #{left} more" if left.positive?)].compact.join("; ")
  end

  # A percent with the amounts it comes from, in the check's own lines: "Kirana: 4.99 ÷ 33.91 = 14.72%"
  def worked_out(working)
    return if working["unit"] != "pct" || counted?(working)

    working["lines"].to_a.compact_blank.first(MAX_NAMED).join("; ").presence
  end

  def day(iso) = (I18n.l(Date.iso8601(iso)) if iso.present?)

  # The stored words of these three carry a date written in the language of the night's run; the rest are given as the check wrote them
  def problem(record, working)
    case record["code"]
    when "signed_late" then ["signed", ("on #{day(record['signed_on'])}" if record["signed_on"].present?), "after the date of the #{nouns(working).first}"].compact.join(" ")
    when "missing" then "no document is on record"
    when "not_signed" then "the document is on record and not signed"
    else record["problem"].presence || "the document is waiting to be read"
    end
  end

  # What is left under the limit, or what would bring the figure back under it
  def room(working)
    remedy = working["remedy"].to_h
    case remedy["kind"]
    when "headroom" then "#{remedy['amount']} more before the limit (#{remedy['pts']})"
    when "headroom_text" then remedy["text"]
    when "breach" then breach_words(remedy)
    end
  end

  def breach_words(remedy)
    over = "#{remedy['over_pts']} over" if remedy["over_pts"]
    back = "back inside if it fell by #{remedy['reduce_by']}" if remedy["reduce_by"]
    raised = "#{remedy['raise_label'].to_s.downcase} rose to #{remedy['raise_to']}" if remedy["raise_to"]
    [over, [back, raised].compact.join(", or if ").presence].compact.join("; ").presence
  end

  def item_columns(item)
    return %i[status assigned_to opened_on fix_by overdue explanation].index_with(nil) unless item

    { status: item.status.humanize.downcase, assigned_to: item.assignee&.full_name || "nobody", opened_on: item.opened_on&.iso8601, fix_by: item.fix_by&.iso8601, overdue: item.overdue?,
      explanation: explanation(@explanations[item.id]) }
  end

  def explanation(request)
    return "none sent" unless request

    "\"#{request.reason.to_s.squish.truncate(REASON_LENGTH)}\" (#{request.status == 'pending' ? 'waiting for approval' : request.status})"
  end

  def note(pack, result)
    finished = @finished[pack.fund_id]
    words = []
    words << result.working_hash["pending_override"]
    words << sales_note(pack.fund_id) if result.outcome == "breach" && result.working_hash["largest"].present? && counts_every_purchase?(pack, result)
    words << nearest_note(pack, result) if result.outcome == "pass" && result.working_hash.key?("failing_groups")
    # ComplianceRun.stale?'s rule
    words << "Not run again since #{I18n.l(result.run_date)}: anything bought, sold or signed after that day is not in it." if finished.nil? || (Time.current - finished) > ComplianceRun::STALE_AFTER
    words.compact_blank.join(" ").presence
  end
end
