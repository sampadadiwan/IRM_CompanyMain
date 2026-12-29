# frozen_string_literal: true

# What the loan actions share: the loan, who may record on it, and the services' own answers. Each service checks and saves under the loan's
# lock, so an action only prepares values and says what will happen (docs/modules/ai/jarvis/jarvis_actions_design.md, Loans).
class JarvisLoanAction < JarvisAction
  LOAN = Field.new(name: "loan_id", type: "id", label: "Loan", about: "the loan's id, from the loans lookup (about list)", required: true)

  # As the loan lookups (McpLoanSupport): lent money names borrowers who are late
  def self.offered_to?(user) = user.entity.permissions.enable_debt_funds? && !LoanPolicy.outsider?(user)

  # Two funds can hold loans on the same terms: the one the step was about, not any of them
  def self.page_of(_record, inputs) = Loan.find_by(id: inputs["loan_id"])

  # Two funds can hold one loan on the same terms, and most changes reach both
  def instrument_id = loan&.investment_instrument_id

  private

  def loan = defined?(@loan) ? @loan : (@loan = find_record("loan_id", Loan))

  def loan_problem
    return "That loan was not found, or you can't open it." unless loan
    return "You can't make changes to #{loan.name}. It needs edit access to #{loan.fund.name}." unless policy_allows?(loan, :record?)

    # What a second change would do depends on the first, which has not happened yet when the card is shown
    "This plan already changes #{loan.name}, or a loan on the same terms. Make this change in a second plan, once the first is done." if one_at_a_time? && changed_earlier?
  end

  def one_at_a_time? = true

  def changed_earlier? = earlier.values.any? { |step| step.action.is_a?(JarvisLoanAction) && step.action.instrument_id == instrument_id }

  # Each step is saved together with "done", so a step that is run again has saved nothing: a new token each time is right
  def token = SecureRandom.uuid

  # The service itself, tried and taken back: its refusal is the one the screen would give
  def refused_by(&) = said(trial(&))

  def said(result) = result.ok? ? nil : "#{result.error}."

  def done!(result)
    raise Failed, "#{result.error}." unless result.ok?
  end

  def cents(name) = inputs[name] && (inputs[name].to_d * 100).round

  def cash(amount) = FundLedgerFormat.money(amount, loan.currency)

  def on(name) = inputs[name]&.to_date

  def loan_source = source(loan.name, LOOKED_UP)

  def heard(label) = source(label, HEARD)

  # Everyone who is emailed that something waits for approval (LoanApprovalNotifier, LoanCreditNotifier)
  def approvers = @approvers ||= EvergreenRecipients.new(loan.fund).approvers.uniq.select { |person| LoanPolicy.new(person, loan).show? }

  def approvers_note
    return "Nobody with the Approver role can see this fund, so nobody is told." if approvers.empty?

    "#{names(approvers.map(&:full_name))} #{approvers.one? ? 'is' : 'are'} emailed that it waits for approval."
  end
end
