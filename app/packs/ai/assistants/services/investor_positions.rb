# frozen_string_literal: true

# Where the firm's investors stand (investor_positions): one investor in every fund, or all of them side by side. What changed hands or was raised
# is InvestorChanges.
#
# Why it exists (Dec 27, 2026): "where does Vridhi stand with us?" took three or four lookups, and the model had to add the funds together and work
# out shares itself. The totals, shares and ranks are worked out here.
#
# A share covers only the funds the user can see: `covers` says so on every row when that is not the whole firm.
class InvestorPositions
  class Refused < StandardError; end

  include CallReview::Formatting

  VIEWS = %w[one compare changes capital_account].freeze
  ONLY = %w[several_funds overdue].freeze
  # sort => the amount it ranks by; nil for one that is no amount and has no share
  SORTS = { "committed" => :committed, "undrawn" => :undrawn, "overdue" => :overdue, "worth" => :worth, "called_share" => nil, "return" => nil }.freeze
  # The last rows: everybody together. JarvisToolRunner does not count these as investors
  OTHERS = PortfolioAttention::OTHERS
  MAX_LISTED = 100
  MAX_NAMES = 10

  def initialize(user:, view:, investor_name: nil, investor_id: nil, fund_id: nil, not_in_fund_id: nil, only: nil, sort: nil, account: {})
    @user = user
    # View capital_account: as_of, split_by and name, as CapitalAccount takes them
    @account = account
    @view = view
    @name = investor_name.to_s.squish.presence
    @investor_id = investor_id.presence&.to_i
    @not_in = not_in_fund_id.presence&.to_i
    @only = only.presence
    @sort = sort.presence || "committed"
    @data = InvestorPositionFolios.new(user:, fund_id: fund_id.presence&.to_i)
  end

  # @return [Array<Hash>, Hash] rows, or { error: } when it cannot be answered as asked
  def call
    @data.check_funds
    case @view
    when "changes" then InvestorChanges.new(user: @user, data: @data, investor_ids: (matching.map(&:investor_id).uniq if asked_for_one?)).rows
    when "capital_account" then account_rows
    when "one" then one_rows
    else compare_rows
    end
  rescue Refused, FundMoneyReading::Refused => e
    { error: e.message }
  end

  private

  def asked_for_one? = @name.present? || @investor_id.present?

  # The folios of the investor asked about. "Family Trust" is two investors: no figure is given until it is known which one
  def matching
    found = @data.all.select { |folio| @investor_id ? folio.investor_id == @investor_id : folio.investor.to_s.downcase.include?(@name.downcase) }
    exact = found.select { |folio| folio.investor.to_s.casecmp?(@name.to_s) }
    found = exact if exact.any?
    names = found.map(&:investor).uniq.sort
    raise Refused, "No investor with a commitment you can see matches that. Check the name with the user." if names.empty?

    if found.map(&:investor_id).uniq.size > 1
      more = " and #{names.size - MAX_NAMES} more" if names.size > MAX_NAMES
      raise Refused, "More than one investor matches: #{names.first(MAX_NAMES).join('; ')}#{more}. Ask the user which one."
    end
    found
  end

  # The opening balance, each movement and the closing one, of a fund or of one investor in it (CapitalAccount)
  def account_rows
    folios = matching if asked_for_one?
    ids = folios ? folios.map(&:fund_id).uniq : @data.funds.keys
    # An account is kept in one fund's books: two are never added
    raise Refused, "A capital account is of one fund: pass fund_id, one of #{ids.map { |id| "#{@data.funds[id].name} (#{id})" }.first(MAX_NAMES).join('; ')}." if ids.many?

    CapitalAccount.new(user: @user, fund_id: ids.first, folios:, **@account).rows
  end

  def currency(folio) = @data.funds[folio.fund_id].currency

  # "180 crore" is 80, 60 and 40 in three funds. Only for an investor in more than one
  def committed_by_fund(list)
    return if list.map(&:fund_id).uniq.one?

    list.group_by(&:fund_id).map { |fund, own| [compared.cents(own, :committed).to_d, @data.funds[fund].name, own] }.sort_by { |cents, *| -cents }
        .map { |cents, name, own| "#{name} #{money(cents, currency(own.first))}" }.join("; ")
  end

  def fund_names(list) = list.map { |folio| @data.funds[folio.fund_id].name }.uniq

  # ---- One investor: a row for each folio, then all of them together ----------------------------------------------------------------------

  def one_rows
    raise Refused, "Say which investor: pass investor_name." unless asked_for_one?

    folios = matching
    figures = InvestorPositionFigures.new(user: @user, data: @data, folios:)
    calls = @data.open_calls(folios.map(&:id))
    rows = folios.map { |folio| folio_row(folio, figures, calls.fetch(folio.id, []), alone: folios.one?) }
    return rows if folios.one?

    # Two currencies are two totals
    rows + folios.group_by { |folio| currency(folio) }.map { |_, list| together_row(list, figures) }
  end

  def folio_row(folio, figures, calls, alone:)
    money_of = ->(cents) { money(cents, currency(folio)) }
    late, waiting = calls.partition { |_, approved, due, *| approved && due && due < Time.zone.today }
    { investor: folio.investor, fund: @data.funds[folio.fund_id].name, folio_id: folio.folio_id, unit_class: folio.unit_class, our_own_money: (true if @data.own?(folio)),
      percent_of_fund: folio.percent&.round(2)&.to_f, **figures.columns([folio]), unpaid_in_all: money_of[figures.cents([folio], :unpaid)],
      overdue_calls: late.map { |name, _, due, owed, _| "#{name}: #{money_of[owed]}, due #{date(due)}, #{(Time.zone.today - due).to_i} days late" }.join("; ").presence,
      calls_to_come: waiting.map { |name, approved, due, owed, called| "#{name}: #{money_of[approved ? owed : called]}, due #{date(due) || 'on no date yet'}#{', not approved' unless approved}" }
                            .join("; ").presence,
      **unit_columns(folio, figures), **folio_currency_columns(folio, figures), committed_on: folio.committed_on&.iso8601, size_rank: (rank([folio]) if alone), note: figures.note([folio]),
      covers: @data.covers, row_type: nil, view_link: commitment_link(folio.id) }
  end

  def together_row(list, figures)
    { investor: list.first.investor, fund: "All together: #{fund_names(list).join('; ')}", **figures.columns(list), unpaid_in_all: money(figures.cents(list, :unpaid), currency(list.first)),
      size_rank: rank(list), note: figures.unmarked_note(list), covers: @data.covers, row_type: OTHERS, view_link: "/investors/#{list.first.investor_id}" }
  end

  def unit_columns(folio, figures)
    return {} unless McpAreas.open?(@user, "units") && folio.units.to_d.nonzero?

    { units: folio.units.to_d.round(4).to_s("F"), price_per_unit: money(figures.price(folio), currency(folio)) }
  end

  # The folio's own currency, stored with each call: never worked out from today's exchange rate
  def folio_currency_columns(folio, figures)
    return {} unless @data.foreign?(folio)

    called, not_approved = figures.folio_calls(folio)
    own = ->(cents) { money(cents, folio.folio_currency) }
    unmarked = figures.unmarked?([folio])
    { folio_currency: folio.folio_currency, committed_in_folio_currency: own[folio.folio_committed], called_in_folio_currency: (own[called] unless unmarked),
      called_not_approved_in_folio_currency: (own[not_approved] if not_approved.positive?), undrawn_in_folio_currency: own[[folio.folio_committed.to_d - called - not_approved, 0].max],
      undrawn_until_calls_are_approved_in_folio_currency: (own[[folio.folio_committed.to_d - called, 0].max] if not_approved.positive? && !unmarked) }
  end

  # "1 of 22", by commitment, among investors of the same currency
  def rank(list)
    sizes = @data.all.select { |folio| currency(folio) == currency(list.first) }.group_by(&:investor_id).transform_values { |own| own.sum { |folio| folio.committed.to_d } }
    mine = sizes[list.first.investor_id]
    "#{sizes.values.count { |size| size > mine } + 1} of #{sizes.size} by commitment"
  end

  # ---- All of them side by side ----------------------------------------------------------------------------------------------------------

  def compare_rows
    check_compare
    wanted = investors_wanted
    # Shares are of everybody in the funds asked about, whoever is listed
    everyone = @data.all.group_by { |folio| [currency(folio), folio.investor_id] }.values
    listed = everyone.select { |list| wanted.nil? || wanted.include?(list.first.investor_id) }
    listed = listed.select { |list| compared.cents(list, :overdue).positive? } if @only == "overdue"
    listed = listed.select { |list| in_several_funds?(list) } if @only == "several_funds"
    raise Refused, "No investor with a commitment you can see fits that." if listed.empty?
    # Without one figure to rank by, the rows would come in order of name and pass for a ranking
    raise Refused, "They cannot be ranked by #{@sort.tr('_', ' ')}: it is not recorded for any of them. Say so." if listed.none? { |list| sort_value(list) }

    rows = listed.group_by { |list| currency(list.first) }.values.flat_map { |same| ranked_rows(same, everyone.select { |list| currency(list.first) == currency(same.first.first) }.flatten) }
    totals = total_rows(listed, everyone)
    rows.size > MAX_LISTED ? CutList.new(rows.first(MAX_LISTED) + totals, total_count: rows.size) : rows + totals
  end

  def check_compare
    raise Refused, "An investor's return is worked out for one fund at a time: pass fund_id." if @sort == "return" && @data.funds.size > 1
    raise Refused, "Leave fund_id out to see who is in several funds." if @only == "several_funds" && @data.funds.size == 1
  end

  def compared = @compared ||= InvestorPositionFigures.new(user: @user, data: @data, folios: @data.all)

  # Over every fund, whatever its currency: a rupee fund and a dollar fund are two rows of one investor
  def in_several_funds?(list) = funds_of.fetch(list.first.investor_id).many?
  def funds_of = @funds_of ||= @data.all.group_by(&:investor_id).transform_values { |own| own.map(&:fund_id).uniq }

  # The same investor's funds in another currency, which this row's money leaves out
  def other_currency_note(list)
    others = funds_of.fetch(list.first.investor_id) - list.map(&:fund_id)
    "Also in #{others.map { |id| "#{@data.funds[id].name} (#{@data.funds[id].currency})" }.join('; ')}: on a row of its own, not added here" if others.any?
  end

  # nil: everybody
  def investors_wanted
    ids = matching.to_set(&:investor_id) if asked_for_one?
    return ids unless @not_in

    others = InvestorPositionFolios.new(user: @user, fund_id: @not_in)
    others.check_funds
    @not_in_name = others.funds.values.first.name
    (ids || @data.all.to_set(&:investor_id)) - others.all.map(&:investor_id)
  end

  def ranked_rows(lists, everyone)
    amount = SORTS[@sort]
    whole = compared.cents(everyone, amount) if amount
    so_far = 0.to_d
    ordered = lists.sort_by { |list| [-(sort_value(list) || -Float::INFINITY), list.first.investor.to_s] }
    ordered.map do |list|
      cents = compared.cents(list, amount) if amount
      so_far += cents.to_d
      { investor: list.first.investor, funds: fund_names(list).join("; "), committed_by_fund: committed_by_fund(list), our_own_money: (true if list.any? { |folio| @data.own?(folio) }), **compared.columns(list), ranked_by: (@sort if sort_value(list)),
        share_percent: (compared.percent(cents, whole) if cents), running_amount: (money(so_far, currency(list.first)) if cents), running_share_percent: (compared.percent(so_far, whole) if cents),
        note: [compared.note(list), other_currency_note(list)].compact.join(". ").presence, covers: @data.covers, row_type: nil, view_link: "/investors/#{list.first.investor_id}" }
    end
  end

  def sort_value(list)
    case @sort
    when "return" then compared.yearly_return(list)
    when "called_share" then compared.called_share(list)
    else compared.cents(list, SORTS[@sort])
    end&.to_d
  end

  # Those listed together, when some were left out, and then everybody
  def total_rows(listed, everyone)
    [listed, everyone].uniq(&:size).flat_map do |lists|
      part = lists.size < everyone.size
      lists.group_by { |list| currency(list.first) }.values.map do |same|
        folios = same.flatten
        total_row(folios, everyone.flatten.select { |folio| currency(folio) == currency(folios.first) }, "#{part ? "Listed#{listed_because}" : 'All investors'} together: #{same.size}")
      end
    end
  end

  def listed_because
    [("overdue" if @only == "overdue"), ("in several funds" if @only == "several_funds"), ("not in #{@not_in_name}" if @not_in)].compact.join(", ").presence&.then { |why| " (#{why})" }
  end

  def total_row(folios, whole, label)
    share = ->(what) { compared.percent(compared.cents(folios, what), compared.cents(whole, what)) if compared.cents(folios, what) }
    # Dates, multiples and returns are each folio's own: none is given for a crowd
    { investor: label, funds: fund_names(folios).join("; "),
      **compared.columns(folios).except(:multiple, :yearly_return, :ratios_as_of, :return_note, :worth_as_of, :up_or_down, :gain_or_loss, :paid_by_worth_date, :received_back_by_worth_date, :paid_by_this_investor),
      share_percent: (share[SORTS[@sort]] if SORTS[@sort]), share_of_committed_percent: share[:committed], share_of_undrawn_percent: share[:undrawn], note: compared.unmarked_note(folios), covers: @data.covers, row_type: OTHERS }
  end
end
