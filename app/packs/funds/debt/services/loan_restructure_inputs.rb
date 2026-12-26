# ⑤ Reads the restructure popup: what was typed, as LoanCreditDecider takes it. Only the fields listed here are ever read, so a
# request can't bring its own figures or snapshot. A request sent again starts from the earlier one, and what is typed wins.
# Worked examples H-C, H-H, E-A — openspec/changes/debt-fund-management/phase4-restructure.md
class LoanRestructureInputs
  FIELDS = %i[choice value share_name share_count share_price share_currency].freeze
  # What an earlier request may fill in
  KEPT = %w[due_ids value_cents share_name share_count share_price_cents share_currency].freeze

  # @param sent [Hash] the form's text, by field name
  # @param again [LoanCreditDecision, nil] the request being sent again
  # @return [Hash] attributes for LoanCreditDecider
  def self.call(loan, sent, again: nil, choice: nil) = new(loan, sent, again, choice).call

  def initialize(loan, sent, again, choice)
    @loan = loan
    @sent = sent.to_h.symbolize_keys
    @again = again
    @choice = (@sent[:choice].presence || choice.presence || again&.choice).to_s.presence_in(LoanCreditDecision::CHOICES.keys)
  end

  def call
    from_before = @again ? { effective_on: @again.effective_on, amount_cents: (@again.amount_cents unless @choice == "add"), reason: @again.reason } : {}
    from_before.merge(choice: @choice, details:)
  end

  private

  def details
    kept = @again && @again.choice == @choice ? @again.details.to_h.slice(*KEPT) : {}
    kept.merge(typed).merge("due_ids" => due_ids(kept)).compact
  end

  # Only what was sent: a field left empty counts, so it can be cleared
  def typed
    { "value_cents" => (cents(:value) if @sent.key?(:value)), "share_name" => (@sent[:share_name].to_s.squish.first(255) if @sent.key?(:share_name)),
      "share_count" => (LoanTerms.number(@sent[:share_count])&.to_s("F") if @sent.key?(:share_count)), "share_price_cents" => (cents(:share_price) if @sent.key?(:share_price)),
      "share_currency" => share_currency }.select { |key, _| key == "share_currency" ? @sent.key?(:share_currency) : @sent.key?(key.delete_suffix("_cents").to_sym) }
  end

  # The loan's own payments, whatever ids are sent
  def due_ids(kept)
    return @loan.loan_dues.where(id: Array(@sent[:due_ids]).compact_blank).pluck(:id) if @sent.key?(:due_ids)
    return kept["due_ids"] if kept.key?("due_ids")

    # Adding interest is about all of it unless someone unticks one; nothing is ever forgiven unless it is ticked
    @choice == "add" ? LoanRestructurePlan.new(@loan, choice: "add", on: nil, principal_cents: nil).payable.map { |payment| payment.due.id } : []
  end

  # As text, the way it comes back from the database
  def cents(field) = LoanTerms.number(@sent[field])&.*(100)&.round&.to_s

  def share_currency = @sent[:share_currency].presence_in([@loan.currency, @loan.fund.currency])
end
