# frozen_string_literal: true

# How many investors of a fund have no conversation written down (list_notes, investors_without_note). An investor counts as having one when there
# is a note on it or on anything of its own: its commitments, KYCs, payments and rows on deals.
class InvestorsWithoutNote
  MAX_NAMES = 50
  # NotePolicy: staff who are not company admins see their own notes, and those on portfolio companies they can open
  OWN_ONLY = "Only the notes this user may see are read: their own, and those on portfolio companies. A colleague may have written others."

  # @return [Boolean] whether this user sees every note of the firm
  def self.all_notes?(user) = user.has_cached_role?(:company_admin)

  # @return [String, nil] said beside notes, a count of them, or none
  def self.limited_to(user) = (OWN_ONLY unless all_notes?(user) || user.curr_role_investor?)

  def initialize(user:, fund:)
    @user = user
    @fund = fund
  end

  # @return [Hash]
  def call
    return { fund: @fund.name, message: "#{@fund.name} has no investors yet." } if investors.empty?

    noted, silent = investors.partition { |id, _name| counts[id].to_i.positive? }.map { |list| list.map(&:last).sort }
    { fund: @fund.name, investors_in_the_fund: investors.size, investors_with_a_note: noted.size, investors_without_a_note: silent.size,
      names_with_a_note: noted.first(MAX_NAMES), names_without_a_note: silent.first(MAX_NAMES),
      more_names_not_listed: (true if [noted.size, silent.size].max > MAX_NAMES),
      what_it_means: "No note means nothing is written down in CapHive, not that nobody spoke to them.",
      counted_on: "the investor, its commitment and payments in this fund, its KYCs and its rows on deals; not its other funds", limited_to: (OWN_ONLY unless self.class.all_notes?(@user)) }.compact
  end

  private

  # [[id, name]] of everyone with a commitment the user may see
  def investors
    @investors ||= Investor.where(id: Pundit.policy_scope(@user, CapitalCommitment).unscope(:order, :select).where(fund_id: @fund.id).select(:investor_id)).pluck(:id, :investor_name)
  end

  def counts = @counts ||= RecordFamily.count_by_investor(Pundit.policy_scope(@user, Note), investors.map(&:first), fund: @fund)
end
