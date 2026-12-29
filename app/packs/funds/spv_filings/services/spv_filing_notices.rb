# ⑦ The one place that decides who is told about filings: people of the SPV's own firm who can see it. Never investors
# or advisors - a filing is the issuer's duty (design › Notifications).
# Worked examples E2, E17, E25, E26 — openspec/changes/us-spv-filings/business-rules.md
module SpvFilingNotices
  TAG = "Compliance".freeze
  # Company admins are told too from this many days before the Form D is due
  URGENT_DAYS = 3

  module_function

  # H1, E25 — at once, then once a day until someone decides
  def confirm_first_sale(offering)
    return if !offering.awaiting_confirmation? || offering.first_sale_alerted_on == Time.zone.today

    fund = offering.fund
    due_on = UsBusinessDay.roll(offering.proposed_first_sale_date + 15)
    # E26 — late, or nearly
    urgent = due_on - Time.zone.today <= URGENT_DAYS
    offering.update!(first_sale_alerted_on: Time.zone.today)
    deliver(deciders(fund, urgent:), fund, "Confirm the first sale date of #{fund.name}: #{day(offering.proposed_first_sale_date)}. Form D is due #{day(due_on)}",
            fund_tab(fund))
  end

  # E2
  def earlier_signature(offering)
    fund = offering.fund
    deliver(deciders(fund), fund, "An earlier signature exists on #{fund.name} (#{day(offering.proposed_first_sale_date)}). The first sale date is #{day(fund.first_sale_date)}",
            fund_tab(fund))
  end

  def new_filings(fund, filings)
    deliver(watchers(fund), fund, "#{ActionController::Base.helpers.pluralize(filings.size, 'new filing')} for #{fund.name}", fund_tab(fund), lines(filings))
  end

  # E17
  def due_soon(fund, filings)
    deliver(watchers(fund), fund, "#{ActionController::Base.helpers.pluralize(filings.size, 'filing')} of #{fund.name} due in #{SpvFiling::REMINDER_DAYS} days or less",
            fund_tab(fund), lines(filings))
  end

  def overdue(fund, filings)
    deliver(watchers(fund), fund, "#{ActionController::Base.helpers.pluralize(filings.size, 'filing')} of #{fund.name} overdue", fund_tab(fund), lines(filings))
  end

  # X8, E22 — only when the status turns to Differs
  def differs(filing)
    deliver(watchers(filing.fund), filing.fund, "The #{filing.name} of #{filing.fund.name} differs from the SEC record. Ask counsel whether an amendment is needed",
            Rails.application.routes.url_helpers.spv_filing_path(filing))
  end

  # People tagged Compliance who can see the SPV; a firm that tags nobody has its admins told
  def watchers(fund)
    staff = staff_of(fund)
    tagged(staff).presence || admins(staff)
  end

  # Those tagged Compliance and the SPV's editors; admins when it is urgent or nobody else would hear
  def deciders(fund, urgent: false)
    staff = staff_of(fund)
    people = tagged(staff) | (staff - admins(staff)).select { |user| FundPolicy.new(user, fund).update? }
    people |= admins(staff) if urgent || people.empty?
    people
  end

  # Few: a firm's active users who can see the fund
  def staff_of(fund)
    User.where(entity_id: fund.entity_id, active: true).includes(:roles, :entity).select { |user| SpvFilingAccess.fund_viewable?(user, fund) }
  end

  def tagged(users)
    # Exact tag, not "Non-Compliance"
    users.select { |user| user.tags.include?(TAG) }
  end

  def admins(users)
    users.select { |user| user.has_cached_role?(:company_admin) }
  end

  def lines(filings)
    filings.sort_by { |f| [f.due_on, f.name] }.map { |f| "#{f.name}: due #{day(f.due_on)}" }
  end

  # The email format, in the bell and the email alike
  def day(date)
    I18n.l(date, format: :email, locale: :en)
  end

  def fund_tab(fund)
    Rails.application.routes.url_helpers.fund_path(fund, tab: "spv-filings-tab")
  end

  def deliver(users, fund, message, path, lines = [])
    users.each { |user| SpvFilingNotifier.with(record: user, entity_id: fund.entity_id, message:, lines:, path:).deliver(user) }
  end
end
