# frozen_string_literal: true

# What each fund charges: every unit class's yearly fee, what it is charged on, carry, hurdle and performance fee, then the side letter terms
# about fees (fund_fees, view terms). The terms as they are set, not what was charged.
class FundFeeTerms < FundFeeView
  NO_TAX_RULE = "No tax on the fee has been recorded for this fund"
  NO_HURDLE = "No hurdle is recorded for this class"

  def call
    classes = data.unit_classes.values.sort_by { |unit| [fund_name(unit.fund_id), unit.name.to_s] }
    classes.map { |unit| class_row(unit) } + FundFeeLetters.new(data).terms.map { |term| letter_row(term) }
  end

  private

  def class_row(unit)
    own = open_ended[[unit.fund_id, unit.name]]
    { row_type: "unit class", fund: fund_name(unit.fund_id), unit_class: unit.name, fee_percent_a_year: percent(unit.fee), charged_on: charged_on(unit.fund_id), setup_fee_percent: (percent(unit.setup) if unit.setup.positive?), carry_percent: percent(unit.carry),
      hurdle_percent_a_year: percent(unit.hurdle), performance_fee_percent: percent(own&.first), performance_hurdle_percent: percent(own&.last), sponsors_own_class: unit.sponsor ? "yes" : nil, investor: nil,
      term: nil, in_force: nil, note: note(unit, own) }
  end

  def letter_row(term)
    { row_type: "side letter", fund: fund_name(term.folio.fund_id), unit_class: term.folio.unit_class, investor: term.folio.investor, term: term.title, in_force: term.in_force,
      note: ("Offers this investor better terms given to another" if term.equal_treatment?) }
  end

  def note(unit, own)
    return "Pays no management fee and no carry" if unit.fee.zero? && unit.carry.zero? && own.nil?

    sentence((NO_HURDLE if unit.carry.positive? && unit.hurdle.nil?), ("The performance fee is this class's own term, not carry" if own),
             (NO_TAX_RULE if unit.fee.positive? && !data.unknown_fee?(unit.fund_id) && !data.taxed?(unit.fund_id)))
  end

  # What the rate is taken of, read from the words of the fund's own rule; nil when they do not say
  def charged_on(fund)
    rule = data.fee_rules[fund].to_s
    return "the commitment" if rule.include?("committed_amount")

    "the value of the units" if rule.match?(/nav/i)
  end

  # [fund id, class name] => [performance fee, its hurdle], of open-ended funds, where the user may read those terms
  def open_ended
    @open_ended ||= if McpAreas.open?(data.user, "evergreen")
                      ::EvergreenClassTerm.joins(:evergreen_fund_setting).where(evergreen_fund_settings: { fund_id: funds.keys }).unscope(:order)
                                          .pluck("evergreen_fund_settings.fund_id", :unit_type, :perf_fee_pct, :hurdle_pct).select { |row| row[2].to_d.positive? }.to_h { |fund, name, *rest| [[fund, name], rest] }
                    else
                      {}
                    end
  end
end
