# frozen_string_literal: true

# What the ten loan lookups share: who may use them, which loans and funds they may read, and one way to write money,
# dates and links. The figures come from the services behind the loan screens; nothing is worked out here.
#
# @see openspec/changes/debt-fund-management/phase7-assistant.md
module McpLoanSupport
  include McpFixedListSupport

  TEXT_MAX = 300

  # X-MA — loans name borrowers who are late, so investors and advisors are offered no loan lookup, even when their own
  # firm has debt funds switched on. The firm's and the user's switches are the `loans` area (X-MC)
  def accessible_by?(user) = !LoanPolicy.outsider?(user)

  # ---------- Finding the loan or the fund ----------

  # X-MB — another firm's loan and a number that doesn't exist read the same
  # @return [Array(Loan, String)] [loan, nil] or [nil, why not]
  def loan_record(user, loan_id) = McpRecordLookup.find(user, "Loan", loan_id)

  # E-MC — a fund without loans says so; a feeder names the master fund that holds them, as its screens do
  # @return [Array(Fund, String)] [fund, nil] or [nil, why not]
  def loan_fund(user, fund_id)
    fund, message = McpRecordLookup.find(user, "Fund", fund_id)
    return [nil, message] unless fund
    return [fund, nil] if lends?(user, fund)

    master = Pundit.policy_scope(user, Fund).find_by(id: fund.master_fund_id) if fund.master_fund_id
    return [nil, "#{fund.name} has no loans of its own. Its master fund holds them: #{master.name} (fund_id #{master.id})"] if master && lends?(user, master)

    [nil, "#{fund.name} has no loans"]
  end

  # The loans of one fund, or of every fund this user can see whose loans are switched on. A fixed number of queries
  # @param fund [Fund, nil] already checked by loan_fund
  # @return [ActiveRecord::Relation]
  def visible_loans(user, fund = nil)
    loans = Pundit.policy_scope(user, Loan)
    return loans.where(fund_id: fund.id) if fund

    funds = Fund.where(id: loans.unscope(:order).distinct.select(:fund_id)).includes(:entity, :evergreen_fund_setting)
    loans.where(fund_id: funds.select { |one| LoanPolicy.enabled?(one) }.map(&:id))
  end

  # The loans a list is about: one loan, a fund's, a borrower's, or all
  # @return [Array(ActiveRecord::Relation, String)] [loans, nil] or [nil, why not]
  def asked_loans(user, fund_id: nil, loan_id: nil, borrower: nil)
    if loan_id.present?
      loan, message = loan_record(user, loan_id)
      return [nil, message] unless loan
    end
    if fund_id.present?
      fund, message = loan_fund(user, fund_id)
      return [nil, message] unless fund
    end
    loans = visible_loans(user, fund)
    loans = loans.where(id: loan.id) if loan
    borrower.present? ? borrowed_by(loans, borrower.to_s.strip) : [loans, nil]
  end

  # ---------- Reading the inputs ----------

  # X-MD — an unknown value is refused, naming the allowed ones, never read as "everything"
  # @return [String, nil] why it can't be used
  def unknown_value(name, value, allowed)
    "#{name} must be one of: #{allowed.join(', ')}" if value.present? && allowed.exclude?(value.to_s)
  end

  # @return [Array(Date, Date), String] either end may be nil; or why they can't be used
  def loan_dates(from_date, to_date)
    from, to = [from_date, to_date].map { |text| text.presence && Date.iso8601(text.to_s) }
    from && to && to < from ? "to_date must be on or after from_date" : [from, to]
  rescue Date::Error
    "Dates must be written as YYYY-MM-DD"
  end

  # ---------- Writing the answer ----------

  # E-MA — whole currency, with the currency beside every amount
  def loan_money(cents, currency) = cents && { amount: (cents.to_d / 100).round(2).to_f, currency: }

  # nil for nothing, so an empty column isn't written
  def loan_money_if_any(cents, currency) = cents.to_d.zero? ? nil : loan_money(cents, currency)

  def loan_link(loan, tab = nil) = tab ? "/loans/#{loan.id}?tab=#{tab}" : "/loans/#{loan.id}"

  # Whose loan it is, on every row
  def loan_name(loan) = { loan_id: loan.id, borrower: loan.borrower_name, loan: loan.name }

  # Text a person typed, returned as data in a field of its own
  def loan_text(text) = text.to_s.squish.truncate(TEXT_MAX, omission: "…").presence

  # The words the loan screens use
  def loan_words = ApplicationController.helpers

  # E-MD — the rows and the true count, so a cut list is never read as all of them
  # @param relation [ActiveRecord::Relation] ordered, with what the rows read preloaded
  # @yieldparam rows [Array<ApplicationRecord>] the page, to read what all of it needs at once
  # @yieldreturn [Array<Hash>]
  def loan_list(name, relation, limit:, **extra)
    total = relation.unscope(:order, :includes, :preload).count(:all)
    rows = yield(relation.limit(capped_limit(limit)).to_a)
    json(cut_note(rows.size, total).merge(extra).merge(name => rows))
  end

  # The most any answer lists. A method, as a class that extends this module can't see its constants
  def most_rows(rows) = rows.first(McpFixedListSupport::MAX_LIMIT)

  def cut_note(shown, total)
    note = "Only #{shown} of #{total} are shown. Say so, and don't count or add up the rows" if shown < total
    { total_count: total, shown:, note: }.compact
  end

  private

  def lends?(user, fund) = LoanPolicy.enabled?(fund) && Pundit.policy_scope(user, Loan).exists?(fund_id: fund.id)

  # A short name would match nearly every borrower, so it must be the whole name
  def borrowed_by(loans, name)
    found = name.length < 3 ? loans.where(borrower_name: name) : loans.where("loans.borrower_name LIKE ?", "%#{Loan.sanitize_sql_like(name)}%")
    found.exists? ? [found, nil] : [nil, "No loan here has a borrower named #{name.truncate(100).to_json}"]
  end
end
