module IoHelper
  def io_magic_link(io, current_user)
    signed_id = io.signed_id(expires_in: 7.days, purpose: "shared_by_#{current_user.id}")
    subdomain = io.entity.sub_domain
    no_password_show_investment_opportunities_url(signed_id:, subdomain:, preview: true, shared_by: current_user.id)
  end

  # ---------------------------------------------------------------- badges

  # [colour, icon, words, tooltip]; the theme's soft badges, as on the other lists
  def io_badge(colour, icon, text, tooltip = nil, css: "")
    data = tooltip ? { bs_toggle: "tooltip" } : {}
    tag.span(class: "badge bg-#{colour}-subtle text-#{colour} #{css}".strip, title: tooltip, data:) do
      tag.i(class: "ti ti-#{icon} me-1") + text
    end
  end

  # Whether an opportunity takes interests
  def io_status_badge(opportunity)
    if opportunity.lock_eoi
      io_badge("secondary", "lock", "Locked", "Interests are locked: nobody can add one")
    elsif opportunity.eoi_deadline_passed?
      io_badge("secondary", "calendar-x", "Closed", "The last date has passed. Staff can still add a late interest")
    elsif opportunity.closing_soon?
      io_badge("info", "clock", "Closing soon", "Investors can add an interest until the last date")
    else
      io_badge("success", "circle-check", "Open", "Investors can add an interest until the last date")
    end
  end

  # "48 days left", "last day", "passed"
  def io_days_left(opportunity)
    days = (opportunity.last_date - Time.zone.today).to_i
    return "passed" if days.negative?

    days.zero? ? "last day" : "#{pluralize(days, 'day')} left"
  end

  def eoi_status_badge(eoi)
    if eoi.withdrawn?
      io_badge("secondary", "arrow-back-up", "Withdrawn", "Taken back by the investor on #{l eoi.withdrawn_at.to_date}")
    elsif eoi.approved
      io_badge("success", "circle-check", "Approved", ("Shares the raise when you allocate" if eoi_firm_view?(eoi)))
    else
      io_badge("info", "hourglass", "Waiting", (eoi_firm_view?(eoi) ? "Not approved yet: gets no allocation" : "Not approved yet"))
    end
  end

  def eoi_kyc_badge(eoi)
    # The opportunity asks for a KYC: say whether it holds the interest up
    return kyc_wait_badge(eoi) if eoi.investment_opportunity.asks_for_kyc?

    kyc = eoi.investor_kyc
    return io_badge("danger", "x", "Missing", "No KYC is linked to this interest") if kyc.nil?

    kyc.verified ? io_badge("success", "check", "Verified") : io_badge("info", "clock", "Not verified")
  end

  # Why this interest cannot be approved yet, or nil
  def eoi_approve_blocked(eoi)
    return eoi.kyc_wait_message if eoi.waiting_for_kyc?

    "Needs a KYC first: this came from a relationship manager" if eoi.investor_kyc.nil? && eoi.user&.has_cached_role?(:rm)
  end

  # For the firm only
  def eoi_verified_badge(eoi)
    eoi.verified ? io_badge("success", "certificate", "Verified", "Your firm has checked this interest") : io_badge("secondary", "certificate-off", "Not yet", "Mark as verified from the row's Actions menu")
  end

  def eoi_data_room_badge(eoi)
    eoi.show_data_room ? io_badge("success", "folder-check", "Open") : io_badge("secondary", "folder-off", "Closed")
  end

  # ---------------------------------------------------------------- figures

  UNIT_SIZES = { "Crores" => 10_000_000, "Lakhs" => 100_000, "Million" => 1_000_000 }.freeze

  # Compact amounts (cards, the investor's page): crores, or lakhs below one crore; millions for other currencies.
  # In full when two decimals of the unit would change it: a min ticket of 25,000 is not "0.02 M"
  def io_money(amount, opportunity)
    units = opportunity.default_currency_units
    units = "Lakhs" if units == "Crores" && amount.to_d.abs < 10_000_000
    size = UNIT_SIZES.fetch(units, 1)
    return money_to_currency(amount, {}) if amount.to_d.abs < size || (amount.to_d % (size / 100)).nonzero?

    money_to_currency(amount, { force_units: units }, short_units: true)
  end

  # Cents of the opportunity's currency, in the page's own units (as its tables)
  def io_cents(cents, opportunity)
    money_to_currency(Money.new(cents, opportunity.currency), params)
  end

  # 80.0 -> "80%", 33.33 -> "33.33%"
  def io_percent(value)
    "#{number_with_precision(value || 0, precision: 2, strip_insignificant_zeros: true)}%"
  end

  # The figures of an opportunity's interests, asked once per page
  def io_totals(opportunity)
    @io_totals ||= {}
    @io_totals[opportunity.id] ||= EoiTotals.for(ExpressionOfInterest.where(investment_opportunity_id: opportunity.id))
  end

  # An info icon with a tooltip, beside a title or a label
  def io_info(text)
    tag.i(class: "ti ti-info-circle text-muted", title: text, tabindex: 0, data: { bs_toggle: "tooltip" }, aria: { label: text })
  end

  # ---------------------------------------------------------------- who is looking

  # The firm's staff (never an investor or their RM). For an interest, whether they are staff of its own firm: asked
  # once per opportunity, as that is what decides. Without one (a list's columns), whether they are a firm's staff
  def eoi_firm_view?(eoi = nil)
    return false if current_user.nil?

    @eoi_firm_views ||= {}
    key = eoi&.investment_opportunity_id
    return @eoi_firm_views[key] if @eoi_firm_views.key?(key)

    @eoi_firm_views[key] = eoi ? policy(eoi).firm_viewer? : policy(ExpressionOfInterest).firm_side?
  end

  def eoi_allocation_shown?(eoi)
    eoi_firm_view?(eoi) || eoi.investment_opportunity.allocations_shown_to_investors?
  end

  # H17 — whether an investor may send an interest: their first, or another for a KYC of theirs not used here yet.
  # eois: theirs that still take part
  def io_may_send_interest?(opportunity, eois)
    return true if eois.empty?

    used = eois.map(&:investor_kyc_id)
    used.all? && InvestorKyc.where(entity_id: opportunity.entity_id, investor_id: eois.map(&:investor_id).uniq).where.not(id: used).exists?
  end

  # [[name, id]] for the interest form: the KYCs of its investor, without those an investor already uses here
  def eoi_form_kycs(eoi)
    return [] if eoi.investor_id.nil?

    kycs = InvestorKyc.where(entity_id: eoi.investment_opportunity.entity_id, investor_id: eoi.kyc_investor_id)
    kycs = eoi.investment_opportunity.kycs_on_our_form(kycs, keep: eoi.investor_kyc_id_in_database)
    # Staff and RMs may use one again
    own = current_user.curr_role_investor? && !current_user.has_cached_role?(:rm)
    kycs = kycs.where.not(id: eoi.other_interests.where.not(investor_kyc_id: nil).select(:investor_kyc_id)) if own
    kycs.pluck(:full_name, :id)
  end

  # Company admins of a firm with the SPV feature
  def io_spv_firm?(opportunity)
    policy(SpvConversion.new(investment_opportunity: opportunity, entity_id: opportunity.entity_id)).create?
  end

  def eoi_investor_name(eoi)
    eoi.investor_name.presence || eoi.investor&.investor_name
  end

  # The quick filters above a list of interests: [[label, key, how many]]. An investor gets only those that match
  # something of theirs, and none about allocations before they may see them
  def eoi_quick_filters(totals, allocation_shown: true)
    filters = [["All", nil, totals.count]] +
              ExpressionOfInterest::QUICK_FILTERS.map { |key, label| [label, key, totals[key.to_sym]] }
    # Staff see Withdrawn only once there is one
    return filters.reject { |_label, key, count| key == "withdrawn" && count.zero? } if eoi_firm_view?

    filters.reject { |_label, key, count| key && (count.zero? || %w[manual withdrawn].include?(key) || (key == "allocated" && !allocation_shown)) }
  end

  # ---------------------------------------------------------------- menus and popups

  # data-* of a button_to that asks first, with the "Immediate Actions" cards; proceed: the word on its button
  def io_popup(title, cards, proceed:, method: :patch, **data)
    { action: "click->confirm#popup", title:, proceed:, method:, msg: spv_action_summary(cards, action: proceed) }.merge(data)
  end

  # One row of an actions menu: icon, label and a line saying what it does, as layouts/_dropdown_tab. With popup:
  # it is a form button that asks first; a disabled one is greyed and its hint says why
  def io_menu_item(icon, label, hint, url = nil, popup: nil, disabled: false, **)
    body = tag.i(class: "ti ti-#{icon} mt-1 text-center", style: "width: 1.25rem") +
           tag.span(tag.span(label, class: "d-block") + tag.small(hint, class: "d-block text-muted text-wrap"))
    css = "dropdown-item d-flex align-items-start gap-2"
    return tag.li(tag.span(body, class: "#{css} disabled", aria: { disabled: true })) if disabled
    # A plain button, e.g. one that opens a modal
    return tag.li(tag.button(body, type: "button", class: css, **)) if url.nil?
    return tag.li(link_to(body, url, class: css, **)) unless popup

    tag.li(button_to(url, method: popup[:method], class: css, data: popup, form: { data: { turbo_frame: "_top" } }, **) { body })
  end

  # ---------------------------------------------------------------- the opportunity's next step

  # What staff should do next, from the record: { now:, then:, link: [label, url, options] }, or nil
  def io_next_step(opportunity, totals)
    allocations = ["View allocations", finalize_allocation_investment_opportunity_path(opportunity)]
    spv_firm = io_spv_firm?(opportunity)

    if opportunity.spv_converted?
      { now: "This opportunity has an SPV.", then: "Its interests and allocations can no longer change." }
    elsif totals.count.zero?
      { now: "Next: tell investors.", then: "Give them access under Manage, then use Notify investors. No interest has come in yet." }
    elsif totals.waiting.positive?
      { now: "Next: decide #{pluralize(totals.waiting, 'waiting interest')}.",
        then: "Then lock interests, allocate#{', lock allocations' if spv_firm} and tell investors.",
        link: ["Show waiting", expression_of_interests_path(investment_opportunity_id: opportunity.id, filter: "waiting"),
               { data: { turbo_frame: "expression_of_interests_list" } }] }
    elsif opportunity.accepting_eois?
      { now: "Next: lock interests when you have enough.", then: "Then allocate#{', lock allocations' if spv_firm} and tell investors." }
    elsif totals.allocated.zero?
      { now: "Next: allocate.", then: "It shares the raise among the approved interests.", link: allocations }
    elsif spv_firm && !opportunity.lock_allocations
      { now: "Next: check the amounts, then lock allocations.", then: "Investors see their amount once they are locked.", link: allocations }
    else
      { now: "Next: tell investors.", then: "Use Notify investors to say the allocations are ready.", link: allocations }
    end
  end

  # ---------------------------------------------------------------- one interest's popups

  # How many contacts are told when this interest is approved: one query for all the interests on the page
  def eoi_contact_count(eoi)
    @eoi_contact_counts ||= begin
      # The page's own interests are loaded (and drawn) anyway
      ids = @expression_of_interests.respond_to?(:map) ? @expression_of_interests.map(&:investor_id) : []
      OpportunityContacts.count_by_investor(ids | [eoi.investor_id])
    end
    @eoi_contact_counts.fetch(eoi.investor_id, 0)
  end

  def eoi_approve_popup(eoi)
    eoi.approved ? eoi_unapprove_popup(eoi) : eoi_do_approve_popup(eoi)
  end

  def eoi_data_room_popup(eoi)
    name = eoi_investor_name(eoi)
    if eoi.show_data_room
      io_popup("Close the data room for #{name}",
               [["red", "ti-folder-off", "#{name} can no longer open it", "Its documents leave their page at once."],
                ["green", "ti-check", "The documents stay", "Other investors keep their access. Nobody is notified."]], proceed: "Close data room")
    else
      io_popup("Open the data room for #{name}",
               [["blue", "ti-folder-check", "#{name} can read its documents", "All of them, now and any you add later."],
                ["green", "ti-bell-off", "Nobody is notified", "You can close it again at any time."]], proceed: "Open data room")
    end
  end

  def eoi_verify_popup(eoi)
    name = eoi_investor_name(eoi)
    if eoi.verified
      io_popup("Clear the verified mark of #{name}",
               [["amber", "ti-certificate-off", "It is no longer marked as verified", "For your firm only. Nobody is notified."],
                ["green", "ti-check", "Nothing else changes", "Approval, KYC and amounts stay as they are."]], proceed: "Clear mark")
    else
      io_popup("Mark #{name} as verified",
               [["blue", "ti-certificate", "Your firm's own check is recorded", "Investors never see it. Nobody is notified."],
                ["green", "ti-check", "Nothing else changes", "Approval, KYC and amounts stay as they are."]], proceed: "Mark as verified")
    end
  end

  def eoi_delete_popup(eoi)
    io_popup("Delete the interest of #{eoi_investor_name(eoi)}",
             [["red", "ti-trash", "#{money_to_currency(eoi.amount, params)} is removed", "With its approval, allocation, documents and notes. This cannot be undone."],
              ["green", "ti-check", "The opportunity, investor and KYC stay", "Nobody is notified."]], proceed: "Delete", method: :delete, turbo: false)
  end

  def eoi_withdraw_popup(eoi)
    io_popup("Withdraw your interest",
             [["red", "ti-x", "Your interest of #{io_money(eoi.amount, eoi.investment_opportunity)} is taken back", "This cannot be undone. #{eoi.entity.name} keeps its own notes and the documents."],
              ["blue", "ti-hand-finger", "You can send a new one", "While the opportunity takes interests."],
              ["grey", "ti-bell-off", "Nobody is notified", "Tell #{eoi.entity.name} yourself if they should know."]], proceed: "Withdraw", method: :delete, turbo: false)
  end

  # Hands a hand-set allocation back to the calculation (H12)
  def eoi_use_calculated_popup
    io_popup("Use the calculated allocation",
             [["blue", "ti-calculator", "Calculated from now on", "The next Allocate works this allocation out with the others."],
              ["green", "ti-lock", "Nothing changes yet", "The amount stays as it is until you run Allocate."]], proceed: "Use calculated")
  end

  # ---------------------------------------------------------------- the opportunity's popups

  def io_lock_interests_popup(opportunity)
    if opportunity.lock_eoi
      reopened = opportunity.eoi_deadline_passed? ? "Only your staff, as the last date has passed." : "Investors, managers and your own staff."
      io_popup("Unlock interests",
               [["blue", "ti-lock-open", "New interests can be added again", reopened],
                ["green", "ti-check", "Existing interests stay", "Nobody is notified."]], proceed: "Unlock interests")
    else
      io_popup("Lock interests",
               [["red", "ti-lock", "No new interests", "Investors, managers and your own staff cannot add one."],
                ["green", "ti-check", "Existing interests stay", "You can still approve and allocate them."],
                ["blue", "ti-lock-open", "You can unlock at any time", "Nobody is notified."]], proceed: "Lock interests")
    end
  end

  def io_allocate_popup(opportunity, totals)
    left = [opportunity.fund_raise_amount_cents - totals.manual_cents, 0].max
    cards = [["blue", "ti-calculator", "The raise is shared again", "#{io_cents(left, opportunity)} among the approved interests not set by hand, in proportion."]]
    if totals.manual.positive?
      cards << ["green", "ti-hand-stop", "#{pluralize(totals.manual, 'amount')} set by hand #{totals.manual == 1 ? 'is' : 'are'} kept", "#{io_cents(totals.manual_cents, opportunity)} in total."]
    end
    cards << ["grey", "ti-bell-off", "Nobody is notified", "It runs in the background. Refresh to see the result."]
    io_popup("Allocate", cards, proceed: "Allocate", method: :post)
  end

  # counts: OpportunityContacts#counts. warning: a card that replaces the last one
  def io_notify_popup(opportunity, title, counts, warning: nil)
    list = link_to("See the list", show_email_list_investment_opportunity_path(opportunity), class: "text-primary")
    io_popup(title,
             [["blue", "ti-mail", "#{pluralize(counts[:contacts], 'contact')} at #{pluralize(counts[:investors], 'investor')}",
               safe_join(["Everyone with access and an approved login. ", list])],
              ["amber", "ti-alert-circle", "Sent at once", "It cannot be recalled."],
              warning || ["grey", "ti-info-circle", "Earlier sends are not checked", "Anyone told before gets it again."]], proceed: "Send")
  end

  def io_delete_popup(opportunity, totals)
    io_popup("Delete #{opportunity.company_name}",
             [["red", "ti-trash", "The opportunity and #{pluralize(totals.count, 'interest')} go", "With their approvals and allocations."],
              ["red", "ti-folder-off", "Its data room, content and access go too", "This cannot be undone."],
              ["green", "ti-check", "Investors and their KYC stay", "Nobody is notified."]], proceed: "Delete", method: :delete, turbo: false)
  end

  private

  def eoi_do_approve_popup(eoi)
    name = eoi_investor_name(eoi)
    opportunity = eoi.investment_opportunity
    approved = opportunity.eoi_amount_cents
    over = approved + eoi.amount_cents - opportunity.fund_raise_amount_cents
    contacts = eoi_contact_count(eoi)

    cards = [["green", "ti-circle-check", "#{money_to_currency(eoi.amount, params)} is approved",
              "Approved goes from #{io_cents(approved, opportunity)} to #{io_cents(approved + eoi.amount_cents, opportunity)}."]]
    cards << ["amber", "ti-alert-circle", "That is #{io_cents(over, opportunity)} over the raise", "The next Allocate scales down amounts not set by hand."] if over.positive?
    # An RM's interest: approving makes the client they named an investor (EoiApprove)
    cards << ["purple", "ti-user-plus", "#{name} becomes your investor", "If they are not one already. The KYC on this interest moves to them."] if eoi.for_rm_client?
    cards << if contacts.positive?
               ["blue", "ti-mail", "#{eoi.investor.investor_name} is told now", "#{pluralize(contacts, 'contact')} #{contacts == 1 ? 'gets' : 'get'} an email and an alert."]
             else
               ["grey", "ti-mail-off", "Nobody is told", "#{eoi.investor.investor_name} has no approved contact."]
             end
    cards << ["grey", "ti-lock", "No allocation yet", "It stays at zero until you run Allocate."] if cards.size < 4 && eoi.allocation_amount_cents.zero?
    io_popup("Approve #{name}", cards, proceed: "Approve")
  end

  def eoi_unapprove_popup(eoi)
    opportunity = eoi.investment_opportunity
    amount = money_to_currency(eoi.amount, params)
    approved = opportunity.eoi_amount_cents
    allocated = io_cents(eoi.allocation_amount_cents, opportunity)

    cards = [["red", "ti-x", "#{amount} leaves the approved total",
              "Approved goes from #{io_cents(approved, opportunity)} to #{io_cents(approved - eoi.amount_cents, opportunity)}."]]
    if eoi.allocation_amount_cents.positive?
      kept = eoi.allocation_manual ? "#{allocated} was set by hand, so it stays reserved." : "#{allocated} is cleared the next time you run Allocate."
      cards << ["amber", "ti-calculator", "Its allocation stays for now", kept]
    end
    cards << ["purple", "ti-user", "The KYC goes back to the manager", "If approving moved it to #{eoi_investor_name(eoi)}."] if eoi.for_rm_client? && eoi.investor_kyc
    cards << ["green", "ti-bell-off", "Nobody is notified", "Approving again later sends a new email."]
    io_popup("Unapprove #{eoi_investor_name(eoi)}", cards, proceed: "Unapprove")
  end
end
