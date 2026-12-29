# frozen_string_literal: true

# The figures of one or more folios as investor_positions gives them: money in the fund's currency, shares in percent, and what must be said with them.
# Folios passed together are always of one currency: nothing here adds two.
class InvestorPositionFigures
  include CallReview::Formatting

  EARLIER_OWNER = "Starts from payments made by an earlier owner, which a transfer copied to this folio. It is not this investor's own return: CapHive does not work that out"
  UNPAID = "The yearly return counts %<amount>s of distributions that have not been paid yet; the multiple does not"
  UNMARKED = "The calls are not marked approved in CapHive, although %<paid>s has been paid on them. Say that; never say that nothing was called"
  PER_INVESTOR = "The return and multiple are kept for the investor's folios together, not for this folio alone"
  NO_WORTH = "What it is worth is not known: no account entries or approved unit price"

  # @param data [InvestorPositionFolios]
  # @param folios [Array<InvestorPositionFolios::Folio>] all that will be asked about, read together
  def initialize(user:, data:, folios:)
    @data = data
    @folios = folios
    @values = InvestorPositionWorth.new(user:, folios:)
  end

  # @param list [Array<Folio>]
  # @param what [Symbol] a key of `read`
  # @return [BigDecimal, nil] cents; nil when it is known for none of them
  def cents(list, what) = list.filter_map { |folio| read(folio)[what] }.then { |known| known.sum if known.any? }

  # Called on approved calls, over everything committed. Where no call was ever marked approved, on all calls
  def called_share(list) = unmarked?(list) ? called_share_with_waiting(list) : percent(cents(list, :called), cents(list, :committed))

  # With calls not approved yet: the share CapHive's screens show
  def called_share_with_waiting(list) = percent(cents(list, :called) + cents(list, :not_approved), cents(list, :committed))

  def unmarked_note(list) = (format(UNMARKED, paid: money(cents(list, :paid), @data.funds[list.first.fund_id].currency)) if unmarked?(list))

  # The price an open-ended fund's units are valued at
  def price(folio) = @values.worth(folio)&.price

  # The best stored return among these folios
  def yearly_return(list) = @values.readings(list).filter_map { |_, ratios| ratios.yearly_return }.max

  # Nothing was marked approved, and yet the money came: "called 0" would be wrong
  def unmarked?(list) = cents(list, :called).to_d.zero? && cents(list, :not_approved).to_d.positive? && cents(list, :paid).to_d.positive?

  # [approved, not approved], in cents of the folio's own currency
  def folio_calls(folio) = money_in.fetch(folio.id, none).then { |sums| [sums.folio_called, sums.folio_not_approved] }

  def percent(part, whole)
    (part.to_d * 100 / whole).round(1).to_f if whole.to_d.positive?
  end

  def columns(list)
    currency = @data.funds[list.first.fund_id].currency
    amount = ->(what) { money(cents(list, what), currency) }
    # Only when there is something to say
    some = ->(what) { amount.call(what) unless cents(list, what).to_d.round.zero? }
    unmarked = unmarked?(list)
    { committed: amount[:committed], called: (amount[:called] unless unmarked), called_not_approved: some[:not_approved], called_share_percent: called_share(list),
      called_share_once_approved_percent: (called_share_with_waiting(list) if some[:not_approved] && !unmarked), paid: amount[:paid],
      paid_by_earlier_owner: some[:earlier], paid_by_this_investor: (amount[:own_paid] if some[:earlier]), received_not_verified: some[:unverified], overdue: amount[:overdue],
      due_later: some[:not_due], undrawn: amount[:undrawn], undrawn_until_calls_are_approved: (amount[:undrawn_approved] if some[:not_approved] && !unmarked), received_back: amount[:back],
      distributed_not_paid: some[:not_paid], distribution_not_approved: some[:proposed], **worth_columns(list, amount), **ratio_columns(list) }
  end

  # What a reader has to know about the folios themselves
  def note(list)
    many = list.size > 1
    words = list.flat_map do |folio|
      said = folio_notes(folio)
      many ? said.map { |text| "#{label(folio, list)}: #{text}" } : said
    end
    words.join(". ").presence
  end

  def label(folio, list)
    fund = @data.funds[folio.fund_id].name
    list.many? { |other| other.fund_id == folio.fund_id } ? "#{fund}, folio #{folio.folio_id}" : fund
  end

  private

  def ids = @ids ||= @folios.map(&:id)
  def money_in = @money_in ||= @data.money_in(ids, since: @values.dates)
  def money_back = @money_back ||= @data.money_back(ids, since: @values.dates)
  def not_paid = @not_paid ||= @data.not_paid(ids)
  def earlier_owner = @earlier_owner ||= @data.earlier_owner(ids)
  def sold = @sold ||= @data.sold(ids)
  def missed_calls = @missed_calls ||= @data.missed_calls(@folios.reject { |folio| @values.open_ended?(folio.fund_id) }, money_in)
  def none = @none ||= InvestorPositionFolios::MoneyIn.new(*Array.new(InvestorPositionFolios::MoneyIn.members.size, 0.to_d))

  # One folio, in cents
  def read(folio)
    @read ||= {}
    @read[folio.id] ||= begin
      into = money_in.fetch(folio.id, none)
      back, back_since = money_back.fetch(folio.id, [0.to_d, 0.to_d])
      agreed, proposed = not_paid.fetch(folio.id, []).partition(&:approved)
      earlier = earlier_owner.fetch(folio.id, 0).to_d
      worth = @values.worth(folio)
      committed = folio.committed.to_d
      { committed:, called: into.called, not_approved: into.not_approved, paid: into.paid, unverified: into.unverified, overdue: into.overdue, not_due: into.not_due,
        earlier:, own_paid: into.paid - earlier, undrawn: [committed - into.called - into.not_approved, 0].max, undrawn_approved: [committed - into.called, 0].max,
        unpaid: [committed - into.paid, 0].max, back:, not_paid: agreed.sum { |one| one.net.to_d }, proposed: proposed.sum { |one| one.net.to_d },
        worth: worth&.cents, carry: worth&.carry, gain: gain(folio, worth, [into.paid, into.paid_since], [back, back_since], earlier),
        paid_then: into.paid - into.paid_since, back_then: back - back_since }
    end
  end

  # Up or down on the day of the valuation: what was paid or got back later is not in that value, so it is left out on both sides
  def gain(folio, worth, paid, back, earlier)
    return if worth.nil? || earlier.positive?
    # Units are counted today and priced on the last dealing day: money moved in between would be on one side only
    return if @values.open_ended?(folio.fund_id) && [paid.last, back.last].any?(&:nonzero?)

    worth.cents + back.first - back.last - paid.first + paid.last
  end

  def worth_columns(list, amount)
    # Up in one fund and not known in another is not an answer for both
    gain = cents(list, :gain) if list.all? { |folio| read(folio)[:gain] }
    { worth: amount[:worth], worth_as_of: each_fund(list) { |folio| @values.worth(folio)&.on }, estimated_carry_not_taken_off: amount[:carry],
      up_or_down: (up_or_down(gain) if gain), gain_or_loss: (money(gain.abs, @data.funds[list.first.fund_id].currency) if gain), **(gain ? money_by_then(list) : {}) }
  end

  # The gain is up to the day of the worth. Money moved since then is in paid and received_back, so those would not add up to it: the amounts it
  # was worked out from are given beside it
  def money_by_then(list)
    return {} if cents(list, :paid_then) == cents(list, :paid) && cents(list, :back_then) == cents(list, :back)

    currency = @data.funds[list.first.fund_id].currency
    { paid_by_worth_date: money(cents(list, :paid_then), currency), received_back_by_worth_date: money(cents(list, :back_then), currency) }
  end

  def up_or_down(gain) = gain.round.zero? ? "level" : { true => "up", false => "down" }[gain.positive?]

  # Stored figures of one folio in one fund: never added or averaged
  def ratio_columns(list)
    readings = @values.readings(list)
    { multiple: each_reading(list, readings) { |ratios| ratios.multiple&.then { |value| "#{value.round(2).to_s('F')}x" } },
      yearly_return: each_reading(list, readings) { |ratios| ratios.yearly_return&.then { |value| "#{value.round(2).to_s('F')}%" } },
      ratios_as_of: each_reading(list, readings, &:on), return_note: return_note(list, readings) }
  end

  # As each_fund, where one reading may be of several folios
  def each_reading(list, readings)
    said = readings.filter_map { |folios, ratios| (value = yield(ratios)) && [folios, value] }
    return if said.empty?
    return iso(said.first.last) if said.sum { |folios, _| folios.size } == list.size && said.map(&:last).uniq.one?

    said.map { |folios, value| "#{labels(folios, list)} #{value.is_a?(Date) ? date(value) : value}" }.join("; ")
  end

  def labels(folios, list) = folios.one? ? label(folios.first, list) : "#{@data.funds[folios.first.fund_id].name}, folios #{folios.map(&:folio_id).join(' and ')} together"

  # The same for every fund: said once. Different ones: each with its fund
  def each_fund(list)
    said = list.filter_map { |folio| (value = yield(folio)) && [folio, value] }
    return if said.empty?
    return iso(said.first.last) if said.size == list.size && said.map(&:last).uniq.one?

    said.map { |folio, value| "#{label(folio, list)} #{value.is_a?(Date) ? date(value) : value}" }.join("; ")
  end

  def iso(value) = value.is_a?(Date) ? value.iso8601 : value

  def return_note(list, readings)
    readings.filter_map do |folios, ratios|
      next if ratios.yearly_return.nil?

      words = [(EARLIER_OWNER if folios.any? { |folio| read(folio)[:earlier].positive? }), unpaid_in_return(folios, ratios.on)].compact.join(". ").presence
      list.size > 1 && words ? "#{labels(folios, list)}: #{words}" : words
    end.push(*(PER_INVESTOR if list.any? { |folio| @values.kept_for_investor?(folio) } && readings.sum { |folios, _| folios.size } < list.size)).join(". ").presence
  end

  # The return takes every distribution payment by its date, paid or not (FundRatioCalcs#irr_distribution_payments)
  def unpaid_in_return(folios, day)
    counted = folios.flat_map { |folio| not_paid.fetch(folio.id, []) }.select { |one| one.date && day && one.date <= day }.sum { |one| one.gross.to_d }
    format(UNPAID, amount: money(counted, @data.funds[folios.first.fund_id].currency)) if counted.positive?
  end

  def commitment_change(folio, currency)
    return if folio.original.to_d.round == folio.committed.to_d.round
    # A buyer's folio is opened empty and filled by the transfer
    return "The commitment came to this folio by a transfer from another investor" if folio.original.to_d.zero? && read(folio)[:earlier].positive?

    "Commitment changed from #{money(folio.original, currency)} to #{money(folio.committed, currency)} after it was made"
  end

  # The seller paid more than its folio shows now (Seshadri: 6.90 crore, of which 3.55 is left there)
  def sold_note(folio)
    parts = sold[folio.id]
    return unless parts

    "#{parts.map { |percent, day| "#{percent}% of this holding was sold on #{date(day)}" }.join('; ')}. The payments already made for the part sold moved with it, " \
      "so paid here is less than this investor paid itself"
  end

  def folio_notes(folio)
    currency = @data.funds[folio.fund_id].currency
    [commitment_change(folio, currency), sold_note(folio),
     ("Commitment is in #{folio.folio_currency}, so its share called in #{currency} moves with the exchange rate" if @data.foreign?(folio)),
     ("Had no part in #{missed_calls[folio.id].join(', ')}" if missed_calls[folio.id]), worth_note(folio),
     unmarked_note([folio])].compact
  end

  def worth_note(folio)
    unless @values.worth(folio)
      problem = @values.problem(folio)
      return problem ? "What it is worth is not given: #{problem}" : NO_WORTH
    end

    day_note(folio.fund_id)
  end

  # Which day the worth is of, when it is not simply that of the newest return
  def day_note(fund_id)
    day = date(@values.dates[fund_id])
    case @values.day_kind(fund_id)
    when :no_return then "No return is stored, so the worth is of #{day}, the newest day with values"
    when :other_day then "The worth is of #{day}, the newest day with values; the newest stored return is of #{date(@values.return_day(fund_id))}, a day without them"
    when :older then "The worth is of #{day}, the day of the newest stored return. Values were also stored later, to #{date(@values.newest_value_day(fund_id))}"
    end
  end
end
