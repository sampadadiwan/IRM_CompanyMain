# frozen_string_literal: true

# Which advisor brought in how many investors, for how much, and how far those have got (advisor_onboarding).
#
# Why it exists (Dec 27, 2026): the fund's Advisor KYC Status page has a row for each advisor and folio, and no screen counts them. An investor with
# two advisors is on two rows there, so adding the rows up counts it twice; here every total counts an investor, a folio and a KYC once.
#
# Five views: advisors (a row each), investors (a row for each investor and advisor), no_advisor, routes (ours against the advisors') and
# can_onboard (who has been given the Onboard permission). What a link is, and who made it: AdvisorLinks.
class AdvisorOnboarding
  class Refused < StandardError; end

  VIEWS = %w[advisors investors no_advisor routes can_onboard].freeze
  SORTS = %w[onboarded investors committed verified].freeze
  # The views a date range makes sense for: it is the day the advisor was linked
  DATED = %w[advisors investors].freeze
  # The firm's own money in its fund is nobody's to bring in
  OWN_CATEGORY = "GP"
  OTHERS = PortfolioAttention::OTHERS
  SUBMITTED = "completed"
  NO_KYC = "no KYC"
  HIDDEN_KYC = "KYC not visible to you"
  NOT_RECORDED = "not recorded"
  STAGE_WORDS = { "not_sent" => "form not sent", "link_sent" => "link sent", "draft_saved" => "draft saved", "completed" => "submitted, waiting for the fund",
                  "verified" => "verified" }.freeze
  MAX_NAMES = 25
  WHAT_THE_WORDS_MEAN = "Onboarded: the advisor's own login added the investor. Linked: the fund's staff added the advisor to an investor who was here already."
  NO_FEE = "CapHive records no fee or commission rate for advisors."
  MAX_ROWS = 500

  # @param from_date, to_date [String, nil] ISO days, on the day the advisor was linked to the investor
  def initialize(user:, view: nil, fund_id: nil, from_date: nil, to_date: nil, advisor_name: nil, investor_name: nil, sort: nil)
    @view = view.presence || "advisors"
    @from = from_date.presence
    @to = to_date.presence
    @advisor_name = advisor_name.presence
    @investor_name = investor_name.presence
    @sort = sort.presence || "onboarded"
    @fund_id = fund_id
    @data = AdvisorLinks.new(user:, fund_id:)
  end

  # @return [Array<Hash>, Hash] rows, or { error: } when the question cannot be answered as asked
  def call
    check_dates
    # "No advisor is recorded" would be wrong for somebody who may see no fund at all
    raise Refused, (@fund_id ? "That fund was not found." : "There is no fund here that you can see.") if @data.funds.empty?
    raise Refused, "`#{@view}` does not take dates: only #{DATED.join(' and ')} do." if (@from || @to) && DATED.exclude?(@view)

    rows = send(:"#{@view}_rows")
    rows.size > MAX_ROWS ? CutList.new(rows.first(MAX_ROWS), total_count: rows.size) : rows
  rescue Refused => e
    { error: e.message }
  end

  private

  def check_dates
    @from, @to = [@from, @to].map { |day| day && Date.iso8601(day) }
    raise Refused, "from_date is after to_date." if @from && @to && @from > @to
  rescue Date::Error
    raise Refused, "Dates are written YYYY-MM-DD."
  end

  # The links asked about: inside the dates, and of the advisor and investor named
  def links
    @links ||= @data.links.select do |link|
      (@from.nil? || link.date >= @from) && (@to.nil? || link.date <= @to) && named?(people[link.user_id]&.name, @advisor_name) && named?(investor(link).name, @investor_name)
    end
  end

  def named?(name, asked) = asked.nil? || name.to_s.downcase.include?(asked.downcase)
  def people = @people ||= @data.advisors(@data.links.map(&:user_id) + onboard_rights.pluck(:user_id))
  def onboard_rights = @onboard_rights ||= @data.onboard_rights
  def investor(link) = @data.investors[link.investor_id]
  def folios_by_investor = @folios_by_investor ||= @data.folios.group_by(&:investor_id)

  # The folios an advisor has for an investor: only in the funds they were given for them
  def folios_of(link) = folios_by_investor.fetch(link.investor_id, []).select { |folio| link.fund_ids.include?(folio.fund_id) }

  # ---- A row for each advisor, then one for all of them together -------------------------------------------------------------------------

  def advisors_rows
    rows = links.group_by(&:user_id).map { |user_id, own| [own, { advisor: people[user_id]&.name, advisor_firm: people[user_id]&.firm, **counts(own), note: note(own), row_type: nil }] }
    # Highest first by what was asked for, the number of investors deciding between equals
    ranked = rows.sort_by { |own, row| [-size(own, row), -row[:investors_total], row[:advisor].to_s] }.map(&:last)
    ranked << { advisor: "All advisors together", advisor_firm: nil, **counts(links), note: together_note, row_type: OTHERS }
  end

  def size(own, row)
    case @sort
    when "investors" then row[:investors_total]
    when "committed" then own.select(&:onboarded).flat_map { |link| folios_of(link) }.uniq(&:id).sum(&:cents)
    when "verified" then row[:kyc_verified_percent] || -1
    else row[:investors_onboarded]
    end
  end

  # Investors, folios and KYCs each count once, however many folios or advisors they have
  def counts(own)
    onboarded = own.select(&:onboarded).map(&:investor_id).uniq
    linked = own.map(&:investor_id).uniq - onboarded
    folios = own.flat_map { |link| folios_of(link) }.uniq(&:id)
    # What an advisor brought in is what they onboarded: one with the largest investors merely linked to them must not come out on top
    brought, others = folios.partition { |folio| onboarded.include?(folio.investor_id) }
    { investors_total: onboarded.size + linked.size, investors_onboarded: onboarded.size, investors_linked: linked.size,
      committed_onboarded: money(brought), committed_linked: money(others),
      onboarded: names(onboarded), linked: names(linked), **kyc_counts(folios) }
  end

  # The report's three groups: verified, submitted and waiting for the fund, and everything before that
  def kyc_counts(folios)
    seen = folios.select { |folio| @data.kycs.key?(folio.kyc_id) }.uniq(&:kyc_id)
    stages = seen.group_by { |folio| stage(folio) }
    verified = stages.fetch("verified", []).size
    unfinished = folios.select { |folio| folio.kyc_id.nil? }.uniq(&:investor_id) + stages.except("verified", SUBMITTED).values.flatten
    { kycs: seen.size, kyc_verified: verified, kyc_submitted: stages.fetch(SUBMITTED, []).size, kyc_to_finish: unfinished.size,
      kyc_verified_percent: (verified * 100.0 / seen.size).round(1).then { |share| share if seen.any? },
      still_to_finish: unfinished.map { |folio| "#{@data.investors[folio.investor_id].name} (#{stage_words(folio)})" }.sort.join("; ").presence }
  end

  def stage(folio) = @data.kycs[folio.kyc_id]&.first

  def stage_words(folio)
    return NO_KYC if folio.kyc_id.nil?

    STAGE_WORDS.fetch(stage(folio).to_s) { stage(folio) ? stage(folio).humanize(capitalize: false) : HIDDEN_KYC }
  end

  # What the counts do not say
  def note(own)
    no_folio = own.select { |link| folios_of(link).empty? }.map(&:investor_id)
    unapproved = own.reject { |link| @data.approved_pairs.include?([link.investor_id, link.user_id]) }.map(&:investor_id)
    expired = own.flat_map { |link| folios_of(link) }.select { |folio| (day = @data.kycs[folio.kyc_id]&.last) && day < Time.zone.today }.map(&:investor_id)
    [["No commitment yet", no_folio], ["Access not approved for", unapproved], ["KYC past its expiry date", expired]]
      .filter_map { |words, ids| "#{words}: #{names(ids.uniq)}." if ids.any? }.join(" ").presence
  end

  def together_note
    return "No investor advisor is recorded for what was asked. #{NO_FEE}" if links.empty? && idle_partners.empty?

    shared = links.group_by(&:investor_id).select { |_id, same| same.size > 1 }.keys
    [("No investor advisor is recorded for what was asked." if links.empty?),
     ("Counted once here though they have more than one advisor: #{names(shared)}." if shared.any?),
     ("May onboard investors and has onboarded none: #{idle_partners.to_sentence}." if idle_partners.any?), WHAT_THE_WORDS_MEAN, NO_FEE].compact.join(" ").presence
  end

  # Said only when all advisors are asked about, and over all time: "none this quarter" is another matter
  def idle_partners
    return [] if @from || @to || @advisor_name || @investor_name

    @idle_partners ||= (onboard_rights.pluck(:user_id).uniq - @data.links.select(&:onboarded).map(&:user_id)).filter_map { |id| people[id]&.name }.sort
  end

  # ---- A row for each investor and advisor -----------------------------------------------------------------------------------------------

  def investors_rows
    rows = links.map do |link|
      folios = folios_of(link)
      { investor: investor(link).name, advisor: people[link.user_id]&.name, advisor_firm: people[link.user_id]&.firm, how: link.onboarded ? "onboarded by the advisor" : "linked by the fund",
        linked_on: link.date.iso8601, linked_by: @data.given_by[[link.investor_id, link.user_id]] || NOT_RECORDED, funds: fund_names(link.fund_ids), committed: money(folios), kyc_status: folios.map { |folio| stage_words(folio) }.uniq.join("; ").presence, note: note([link]) }
    end
    # Asked for one investor by name: say that it has none, rather than return nothing
    rows += without_advisor if @investor_name && @advisor_name.nil?
    rows.sort_by { |row| [row[:investor], row[:advisor].to_s] }
  end

  def without_advisor
    asked = @data.investors.values.select { |one| named?(one.name, @investor_name) }
    raise Refused, "No investor with a commitment is called #{@investor_name}." if asked.empty?

    advised = @data.links.to_set(&:investor_id)
    asked.reject { |one| advised.include?(one.id) }.map do |one|
      folios = folios_by_investor.fetch(one.id, [])
      { investor: one.name, advisor: nil, advisor_firm: nil, how: "no advisor recorded", linked_on: nil, linked_by: nil, funds: fund_names(folios.map(&:fund_id).uniq), committed: money(folios),
        kyc_status: folios.map { |folio| stage_words(folio) }.uniq.join("; ").presence, note: "No advisor is recorded for this investor." }
    end
  end

  # ---- Investors with a commitment and no advisor, and how all of them came --------------------------------------------------------------

  # Folios by how their investor came. Our own money is told folio by folio: some firms give their own commitment category LP and a GP unit
  # class. An investor with several advisors is onboarded if any of them did it
  def by_route
    @by_route ||= begin
      mine = @data.links.group_by(&:investor_id)
      @data.folios.group_by do |folio|
        next :own if folio.gp || @data.investors[folio.investor_id].category == OWN_CATEGORY
        next :none unless mine.key?(folio.investor_id)

        mine[folio.investor_id].any?(&:onboarded) ? :onboarded : :linked
      end
    end
  end

  def no_advisor_rows
    without = by_route.fetch(:none, []).group_by(&:investor_id)
    without.keys.map { |id| @data.investors[id] }.select { |one| named?(one.name, @investor_name) }.sort_by(&:name).map do |one|
      folios = without[one.id]
      { investor: one.name, category: one.category, funds: fund_names(folios.map(&:fund_id).uniq), committed: money(folios), view_link: "/investors/#{one.id}" }
    end
  end

  def routes_rows
    words = { onboarded: "onboarded by an advisor", linked: "onboarded by us, advisor linked", none: "onboarded by us, no advisor", own: "our own commitment (GP)" }
    rows = words.filter_map { |route, text| (folios = by_route[route]) && route_row(text, folios) }
    rows << route_row("everyone with a commitment", @data.folios).merge(row_type: OTHERS)
  end

  def route_row(route, folios)
    ids = folios.map(&:investor_id).uniq
    { route:, investors_total: ids.size, committed: money(folios), investors: names(ids), row_type: nil }
  end

  # ---- Who may onboard ------------------------------------------------------------------------------------------------------------------

  def can_onboard_rows
    onboard_rights.filter_map do |right|
      person = people[right[:user_id]]
      next unless person && named?(person.name, @advisor_name)

      brought = @data.links.select { |link| link.user_id == person.id && link.onboarded && link.fund_ids.include?(right[:fund_id]) }.map(&:investor_id).uniq
      { advisor: person.name, advisor_firm: person.firm, fund: @data.funds[right[:fund_id]].name, permission_given_on: right[:on].iso8601, given_by: right[:by],
        investors_onboarded: brought.size, onboarded: names(brought) }
    end
  end

  # ---- Words ----------------------------------------------------------------------------------------------------------------------------

  # Currencies are never added together
  def money(folios)
    folios.group_by { |folio| @data.funds[folio.fund_id].currency }.sort.map { |currency, same| Money.new(same.sum(&:cents), currency).format }.join(" + ").presence
  end

  def fund_names(ids) = ids.map { |id| @data.funds[id].name }.sort.join("; ").presence

  def names(ids)
    all = ids.map { |id| @data.investors[id].name }.sort
    all.size > MAX_NAMES ? "#{all.first(MAX_NAMES).join('; ')} and #{all.size - MAX_NAMES} more" : all.join("; ").presence
  end
end
