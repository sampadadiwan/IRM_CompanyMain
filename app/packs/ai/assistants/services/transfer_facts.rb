# frozen_string_literal: true

# What moved with each transfer of units, and what the units were worth to us just before it. Read by InvestorChanges.
#
# FundUnitTransferService copies the seller's payments onto the buyer's folio with the transfer's id, and scales down the seller's own. So the money
# that moved is the sum of the buyer's copies. Read once for all the transfers asked about.
class TransferFacts
  FMV = InvestorPositionWorth::FMV
  VALUE_NAMES = InvestorPositionWorth::VALUE_NAMES

  def initialize(user:, transfers:)
    @user = user
    @transfers = transfers
  end

  # @return [BigDecimal, nil] the units that passed to the buyer
  def units(transfer)
    received = units_all.select { |folio_id, day, quantity, _, _, moved| folio_id == transfer.to && moved == "in" && day == transfer.date && quantity.to_d.positive? }
    # Two transfers to one folio on a day: only the transfer's id, when the words hold it, tells them apart
    received = received.select { |row| transfer.token.present? && row[3].to_s.include?(transfer.token) } unless received.one?
    received.first[2].to_d if received.one?
  end

  # @return [Array<Array>] [call name, cents] of each verified payment copied to the buyer
  def payments(transfer) = copied(remittances, transfer).select { |row| row[3] }.map { |row| [row[4], row[2].to_d] }

  # @return [BigDecimal] distributions already paid to the seller that were copied to the buyer
  def distributions(transfer) = copied(distribution_payments, transfer).sum(0.to_d) { |row| row[2].to_d }

  # @return [Array] what stands as paid on the seller's folio and on the buyer's
  def paid(transfer) = [transfer.from, transfer.to].map { |id| remittances.select { |row| row[0] == id && row[3] }.sum(0.to_d) { |row| row[2].to_d } }

  # Our value of one unit on the last valuation day before the sale, before estimated carry
  # @return [Array, nil] [cents, day]
  def value_per_unit(transfer)
    if open_ended.include?(transfer.fund_id)
      _, _, day, cents = prices.rfind { |fund_id, unit_class, on, _| fund_id == transfer.fund_id && unit_class == class_of(transfer) && on <= transfer.date }
      return cents && [cents.to_d, day.to_date]
    end

    day = days.fetch(transfer.from, []).select { |on| on <= transfer.date }.max
    held = units_before(transfer, day)
    [whole_value(transfer, day) / held, day] if held.positive? && whole_value(transfer, day)
  end

  private

  # What the seller held on that day, before the sale. A sale made on the valuation day itself took its units out on that day
  def units_before(transfer, day)
    return 0.to_d unless day

    units_all.select { |folio_id, on, *, moved| folio_id == transfer.from && on && on <= day && !(moved == "out" && on == transfer.date) }.sum(0.to_d) { |row| row[2].to_d }
  end

  def folio_ids = @folio_ids ||= @transfers.flat_map { |transfer| [transfer.from, transfer.to] }.uniq
  def fund_ids = @transfers.map(&:fund_id).uniq
  def scope(klass) = klass.where(id: Pundit.policy_scope!(@user, klass).unscope(:order).reselect(klass.arel_table[:id])).unscope(:order)

  # ---- Records copied with the transfer's id ----------------------------------------------------------------------------------------------

  def remittances
    @remittances ||= scope(::CapitalRemittance).where(capital_commitment_id: folio_ids).joins(:capital_call).order("capital_calls.call_date", "capital_calls.id")
                                               .pluck("capital_remittances.capital_commitment_id", "capital_remittances.json_fields", "capital_remittances.collected_amount_cents",
                                                      "capital_remittances.verified", "capital_calls.name")
  end

  def distribution_payments
    @distribution_payments ||= scope(::CapitalDistributionPayment).where(capital_commitment_id: @transfers.map(&:to), completed: true).pluck(:capital_commitment_id, :json_fields, :net_payable_cents)
  end

  def copied(rows, transfer)
    return [] if transfer.token.blank?

    rows.select { |folio_id, fields, *| folio_id == transfer.to && fields.is_a?(Hash) && fields.values_at(*::TransferredUnits::TOKENS).include?(transfer.token) }
  end

  # ---- Units ------------------------------------------------------------------------------------------------------------------------------

  # [folio id, day, quantity, words, class, in or out]; the words only tell which transfer a unit belongs to and are never returned
  def units_all = @units_all ||= scope(::FundUnit).where(capital_commitment_id: folio_ids).pluck(:capital_commitment_id, :issue_date, :quantity, :reason, :unit_type, :transfer)
  def class_of(transfer) = units_all.find { |row| row[0] == transfer.from }&.at(4)

  # ---- Our value before the sale -----------------------------------------------------------------------------------------------------------

  # The seller's holding before the sale, whole. Its entries were scaled down by what was sold, so what is left is scaled back up; when all of it
  # was sold the buyer's copies are the holding, unless the buyer had entries of its own on that day
  def whole_value(transfer, day)
    @whole ||= {}
    @whole[transfer.id] ||= begin
      kept = 1 - (transfer.percent.to_d / 100)
      scaled = transfer.with_ledger && !transfer.left_out.to_s.split(",").map(&:strip).intersect?(VALUE_NAMES)
      if !scaled then value(transfer.from, day)
      elsif kept.positive? then value(transfer.from, day)&./(kept)
      elsif entries.select { |folio_id, on, *| folio_id == transfer.to && on.to_date == day }.pluck(2).tally.values.all?(1) then value(transfer.to, day)
      end
    end
  end

  def value(folio_id, day)
    parts = entries.select { |id, on, *| id == folio_id && on.to_date == day }
    # A figure kept for each company, or under two types, is read once (FolioValueReading)
    found = parts.group_by { |row| row[2] }.values.map { |rows| FolioValueReading.of(rows.map { |row| row.drop(3) }) }
    found.sum(&:cents) if found.any? && found.none?(&:problem)
  end

  def ledger = Pundit.policy_scope!(@user, ::AccountEntry).unscope(:order).where(account_entries: { fund_id: fund_ids, cumulative: false })

  # folio id => the days it was valued on. The folios of these transfers only
  def days
    @days ||= if McpAreas.open?(@user, "account_entries")
                ledger.where(account_entries: { capital_commitment_id: @transfers.map(&:from), name: FMV }).distinct
                      .pluck("account_entries.capital_commitment_id", "account_entries.reporting_date").group_by(&:first).transform_values { |rows| rows.map { |row| row.last.to_date } }
              else
                {}
              end
  end

  # Named entries of these folios on the valuation days only
  def entries
    @entries ||= begin
      wanted = @transfers.filter_map { |transfer| days.fetch(transfer.from, []).select { |on| on <= transfer.date }.max }.uniq
      ledger.where(account_entries: { capital_commitment_id: folio_ids, name: VALUE_NAMES, reporting_date: wanted }).distinct
            .pluck("account_entries.capital_commitment_id", "account_entries.reporting_date", "account_entries.name", *FolioValueReading::COLUMNS)
    end
  end

  def open_ended = @open_ended ||= McpAreas.open?(@user, "evergreen") ? ::EvergreenFundSetting.where(fund_id: fund_ids).pluck(:fund_id).to_set : Set.new

  def prices
    @prices ||= scope(::FundNav).where(fund_id: open_ended.to_a, status: "approved").order(:nav_date).pluck(:fund_id, :unit_type, :nav_date, :nav_per_unit_cents).select(&:last)
  end
end
