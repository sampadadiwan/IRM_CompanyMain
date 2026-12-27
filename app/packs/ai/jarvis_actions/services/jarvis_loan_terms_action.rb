# frozen_string_literal: true

# What sending and approving a loan's terms share. The terms belong to the instrument, so every fund that lent on it is changed and told
class JarvisLoanTermsAction < JarvisLoanAction
  FIELDS = [LOAN].freeze

  def figures = { "version" => version.id, "terms" => Digest::SHA256.hexdigest(version.terms.to_json), "from" => version.effective_from.to_s, "loans" => loans.map(&:id) }

  private

  def version = loan.latest_version

  def loans = @loans ||= Loan.where(investment_instrument_id: loan.investment_instrument_id).includes(:fund).order(:id).to_a

  # As LoanApprovalNotifier picks them: the approvers of each fund, who may open its loan
  def approvers
    @approvers ||= loans.flat_map { |row| EvergreenRecipients.new(row.fund).approvers.select { |person| LoanPolicy.new(person, row).show? } }.uniq
  end

  def words = LoanTermsDescriber.call(version.terms, currency: loan.currency).to_s.truncate(600)

  def described = "Version #{version.version_no}, #{cash(LoanTerms.cents(version.terms.dig('principal', 'face_value')))}"

  # A fund the person can't open is counted, never named
  def others_note
    others = loans.reject { |row| row.id == loan.id }
    return if others.empty?

    # Counted by fund, not by name: two funds can share one
    seen = Pundit.policy_scope!(user, Loan).where(id: others.map(&:id)).includes(:fund).map(&:fund).uniq
    hidden = (others.map(&:fund_id).uniq - seen.map(&:id)).size
    "The same terms are used by #{[*seen.map(&:name), ("#{hidden} #{'fund'.pluralize(hidden)} you can't open" if hidden.positive?)].compact.to_sentence}."
  end
end
