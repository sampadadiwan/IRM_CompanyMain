class DemoEntity
  # The firm's own wording for the emails its funds send, at every level the app looks at:
  #   company           KYC emails, documents, investment opportunities
  #   fund              call, payout and ad-hoc emails of each closed-ended fund; every dealing email of the open-ended one
  #   one call / payout wording of its own, used before the fund's
  # Why: without templates every email has CapHive's standard text, and nobody can see which level wins.
  #
  # Nothing is sent here. No template has a WhatsApp text, on purpose: the sandbox setting redirects emails only, so a WhatsApp
  # message would go to whatever number the demo user has.
  class NotificationDesk
    KYC = "InvestorKyc".freeze
    CALL = "CapitalCall".freeze
    PAYOUT = "CapitalDistribution".freeze
    DOCUMENT = "Send Document".freeze
    OPPORTUNITY = "InvestmentOpportunity".freeze
    EVERGREEN = "Evergreen".freeze
    # This email's layout puts "Dear <investor>" above the template, so the template must not greet again
    GREETED_BY_THE_APP = "notify_capital_remittance_payment".freeze

    # Rows: [email, subject, paragraphs, other settings]. A subject is sent as typed (only Evergreen fills in placeholders there),
    # so %<firm>s and %<fund>s are filled in when the template is made. {{...}} is filled in for each recipient.
    #
    # Where one email has several templates, a send that names none uses the newest, so the everyday one comes last.
    COMPANY = {
      KYC => [
        ["notify_kyc_required", "%<firm>s: please complete your KYC",
         ["We need your KYC before we can accept your commitment. Keep your PAN, address proof and a cancelled cheque ready.", "It takes about ten minutes, and you can save and come back."]],
        ["kyc_required_reminder", "%<firm>s: final reminder, your KYC is still incomplete",
         ["Our earlier reminders have not been answered. We cannot issue units or pay distributions on {{investor_name}} until the KYC is complete."], { tag: "Final" }],
        ["kyc_required_reminder", "%<firm>s: a reminder to complete your KYC", ["The KYC for {{investor_name}} is still open. Please finish it when you can."], { tag: "First" }],
        ["notify_updates_requested", "%<firm>s: your KYC needs a correction", ["Something in the KYC for {{investor_name}} needs to be corrected or updated. Please open the form, change it and submit it again."]],
        ["notify_kyc_reopened", "%<firm>s: your KYC is open for changes", ["{{reopen_message}}", "Please open the form, make your changes and submit it again."]],
        ["notify_kyc_change_requested", "KYC change requested: please re-open", ["{{update_request}}", "Open the KYC and click Re-open KYC, or call the investor if the request is not clear."]],
        ["notify_kyc_updated", "KYC updated: please review", ["The KYC of {{investor_name}} was changed. Check the changes before the next call or payout."]],
        ["notify_kyc_submitted", "KYC submitted: ready to verify", ["{{investor_name}} submitted a KYC. Please verify it within two working days."]],
        ["notify_bank_details_changed", "%<firm>s: your bank details were changed",
         ["The bank account for {{investor_name}} was changed: {{bank_change_summary}}.", "If you did not ask for this, call us at once. We will hold all payouts."]],
        ["notify_bank_change_review", "Bank details changed: a second person must verify",
         ["{{bank_change_maker}} changed the bank account of {{investor_name}}: {{bank_change_summary}}.", "Call the investor on a known number before you verify."]]
      ],
      DOCUMENT => [
        ["send_document", "%<firm>s: your agreement for signature", ["Your agreement, {{document_name}}, is attached. Please read it and sign it within seven days."]],
        ["send_document", "%<firm>s: a document for your records", ["{{document_name}} is attached for your records. No action is needed."]],
        ["send_portfolio_investment_report", "%<firm>s: portfolio investment report", ["The report {{document_name}} is attached. It is confidential: please do not forward it."]]
      ],
      OPPORTUNITY => [
        ["notify_open_for_interests", "%<firm>s: co-investment open for interest", ["{{company_name}} is open for co-investment. Enter the amount you are interested in. It is not a commitment."]],
        ["notify_allocation", "%<firm>s: your co-investment allocation", ["Allocations for {{company_name}} are final. Log in to see yours."]]
      ]
    }.freeze

    FUND = {
      CALL => [
        ["notify_capital_remittance", "%<fund>s: capital call notice",
         ["{{capital_call_name}}: please pay {{call_amount}} by {{due_date}} for folio {{folio_id}} ({{kyc_full_name}}).", "The notice with the bank details is attached. Quote your folio number with the payment."], { show_details: true }],
        ["reminder_capital_remittance", "%<fund>s: capital call payment reminder", ["We have not yet matched your payment for {{capital_call_name}}, due on {{due_date}}, folio {{folio_id}}.", "If you have paid, please send us the bank reference."]],
        ["notify_capital_remittance_payment", "%<fund>s: payment received", ["Thank you. We received {{payment_amount}} for {{capital_call_name}}, folio {{folio_id}}."]]
      ],
      PAYOUT => [
        ["send_notification", "%<fund>s: distribution notice", ["{{fund_name}} is paying {{net_payable_amount}} on folio {{folio_id}} to your registered bank account.", "Your notice is attached. Please tell us if your bank details have changed."], { show_details: true }]
      ]
    }.freeze

    # Written once, sent by hand from the template's own page
    AD_HOC = [
      ["adhoc_fund_notification", "%<fund>s: annual investor meeting", ["The annual meeting of {{fund_name}} is next month. The agenda and the portfolio review will follow.", "Your folio: {{folio_id}}, commitment {{committed_amount}}."]],
      ["adhoc_kyc_notification", "%<fund>s: please confirm your details", ["Please check that the address, tax and bank details we hold for {{kyc_full_name}} are still right."]]
    ].freeze

    # Only two investors have a side letter: the rest are skipped, and the sender gets the list
    SIDE_LETTER_NOTE = ["adhoc_fund_notification", "%<fund>s: your side letter", ["A copy of the side letter for folio {{folio_id}} is attached for your records."],
                        { attachment_names: "Side Letter", attachment_mandatory: true }].freeze

    OPEN_ENDED = { EVERGREEN => [
      ["subscription_acknowledgement", "{{fund_name}}: we have your subscription request", ["We received your request to invest {{requested_amount}} in class {{unit_class}}. It will be dealt on {{dealing_date}}; the cut-off is {{cutoff_date}}."]],
      ["redemption_acknowledgement", "{{fund_name}}: we have your redemption request", ["We received your redemption request on folio {{folio_id}}. It will be dealt on {{dealing_date}}, at that day's NAV."]],
      ["request_cancelled", "{{fund_name}}: your request was cancelled", ["Your {{request_type}} request on folio {{folio_id}} was cancelled. If you did not ask for this, please call us."]],
      ["request_rolled", "{{fund_name}}: your request moved to {{dealing_date}}", ["Your {{request_type}} request was not ready by the cut-off, so it moved to {{dealing_date}}. The new cut-off is {{cutoff_date}}."]],
      ["gate_notice", "{{fund_name}}: redemption partly filled", ["Redemptions were above the fund's limit, so part of your request was filled: {{units_dealt}} units at {{nav_per_unit}}, worth {{amount_dealt}}.", "Not filled: {{units_carried}} units. Log in to see what happens to them."]],
      ["payment_instructions", "{{fund_name}}: how to pay", ["Please pay {{requested_amount}} before {{cutoff_date}}.", "{{payment_instructions}}"]],
      ["contract_note", "{{fund_name}}: units allotted", ["{{units_dealt}} class {{unit_class}} units were allotted on folio {{folio_id}} at {{nav_per_unit}} per unit, for {{amount_dealt}}."], { show_details: true }],
      ["redemption_advice", "{{fund_name}}: redemption dealt", ["{{units_dealt}} units were redeemed on folio {{folio_id}} at {{nav_per_unit}} per unit. The net amount payable is {{net_paid}}."], { show_details: true }],
      ["payment_reminder", "{{fund_name}}: payment due by {{cutoff_date}}", ["We have not received your payment of {{requested_amount}}. Unpaid requests move to the next dealing date."]],
      ["action_needed", "{{fund_name}}: one step left on your request", ["Your {{request_type}} request is waiting for: {{pending_step}}. Please finish it before {{cutoff_date}}."]],
      ["payment_received", "{{fund_name}}: payment received", ["Thank you. Your payment for the request of {{requested_amount}} has arrived. Units will be allotted on {{dealing_date}}."]],
      ["units_unlocked", "{{fund_name}}: units now free to redeem", ["The lock-in has ended on {{unlocked_units}} units. You can now redeem them on any dealing date."]],
      ["nav_update", "{{fund_name}}: NAV for {{nav_date}}", ["Your {{holding_units}} units in {{fund_name}} are worth {{holding_value}} at the NAV of {{nav_date}}."]]
    ] }.freeze

    # [fund one's call or payout, template]: wording that fits only that record
    ONE_RECORD = {
      "Call 4" => ["reminder_capital_remittance", "Second reminder: capital call overdue", ["{{capital_call_name}} was due on {{due_date}} and is still unpaid on folio {{folio_id}}.", "The fund agreement allows interest on late payments. Please call us this week."]],
      # Half-written and switched off: Call 5 still uses the fund's wording
      "Call 5" => ["notify_capital_remittance", "DRAFT: call for fees and reserves", ["Draft, waiting for counsel. Please pay {{call_amount}} by {{due_date}}."], { enabled: false }],
      "Call 6" => ["notify_capital_remittance", "Capital call for a new platform investment", ["{{capital_call_name}} pays for a new platform investment. Please pay {{call_amount}} by {{due_date}}, folio {{folio_id}}.", "The investment note is in your data room."], { show_details: true }],
      "Distribution 3" => ["send_notification", "Escrow release: distribution notice", ["The escrow from an earlier exit was released. {{net_payable_amount}} will be paid on folio {{folio_id}}."], { show_details: true }]
    }.freeze

    # funds: the closed-ended funds, oldest first; open_fund: nil when it was not built
    def initialize(entity:, market:, funds:, user:, say:, open_fund: nil)
      @entity = entity
      @market = market
      @funds = funds
      @open_fund = open_fund
      @user = user
      @say = say
    end

    def run
      write(@entity, COMPANY)
      @funds.each { |fund| write(fund, FUND.merge(nil => fund == @funds.first ? [*AD_HOC, SIDE_LETTER_NOTE] : AD_HOC)) }
      write(@open_fund, OPEN_ENDED.merge(nil => AD_HOC)) if @open_fund
      ONE_RECORD.each { |name, row| write(record(name), nil => [row]) }
      @say.call("  Custom notifications: #{templates.group(:owner_type).count.map { |type, count| "#{type} #{count}" }.join(', ')}")
      self
    end

    def checks
      [["every email of the company and its funds has the firm's wording", uncovered.empty?],
       ["every placeholder exists for its email", templates.all? { |template| unknown_placeholders(template).empty? }],
       ["no template would send a WhatsApp message", templates.where.not(whatsapp: [nil, ""]).none?],
       ["a call's own wording wins, a switched-off one gives way to the fund's", levels_resolve?],
       ["the app's emails come out with every placeholder filled in", previews.all? { |subject, html| subject.present? && html.exclude?("{{") && subject.exclude?("{{") }]]
    end

    # The emails as the app builds them (built, not sent), as [subject, html]
    def previews
      mails = [call_mail("Call 4", :reminder_capital_remittance), call_mail("Call 4", :notify_capital_remittance), payment_mail, payout_mail, kyc_mail]
      mails += [nav_mail, *fill_mails] if @open_fund
      # Less the HTML comments: the app's layout explains {{placeholder}} in one
      mails.map { |mail| [mail.subject, (mail.html_part || mail).body.decoded.gsub(/<!--.*?-->/m, "")] }
    end

    private

    def templates = CustomNotification.where(entity: @entity)

    def write(owner, rows_by_type)
      names = { firm: @entity.name, fund: owner.is_a?(Fund) ? owner.name : nil }
      rows_by_type.each do |for_type, rows|
        rows.each do |email_method, subject, paragraphs, settings|
          greeting = "Dear {{user_full_name}}," unless email_method == GREETED_BY_THE_APP
          body = [greeting, *paragraphs.map { |text| @market.local(text) }, "Regards,<br>{{entity_name}}"].compact.map { |text| "<div>#{text}</div>" }.join("<div><br></div>")
          CustomNotification.create!(entity: @entity, owner:, for_type:, email_method:, subject: format(subject, names), body:, **settings.to_h)
        end
      end
    end

    # Call 6 and its like are found by the start of their name: the rest of it is prose
    def record(name)
      fund = @funds.first
      pattern = "#{name} %"
      name.start_with?("Call") ? fund.capital_calls.find_by!("name LIKE ?", pattern) : fund.capital_distributions.find_by!("title LIKE ?", pattern)
    end

    # Emails the form offers for a kind of template, less the ones that have one: a new email in the app shows up here
    def uncovered
      owners = [[@entity, COMPANY], *@funds.map { |fund| [fund, FUND.merge(nil => AD_HOC)] }]
      owners << [@open_fund, OPEN_ENDED.merge(nil => AD_HOC)] if @open_fund
      owners.flat_map do |owner, kinds|
        kinds.keys.flat_map do |for_type|
          offered = CustomNotification.new(entity: @entity, owner:, for_type:).email_methods
          offered - templates.enabled.where(owner:, for_type:).pluck(:email_method)
        end
      end
    end

    def unknown_placeholders(template)
      "#{template.subject} #{template.body}".scan(CustomNotification::PLACEHOLDER_REGEXP).flatten - template.placeholders_for(template.email_method)
    end

    def levels_resolve?
      notice = "notify_capital_remittance"
      record("Call 6").custom_notification(notice).owner_type == "CapitalCall" &&
        record("Call 5").custom_notification(notice).owner_type == "Fund" &&
        record("Distribution 3").custom_notification("send_notification").owner_type == "CapitalDistribution"
    end

    def build_mail(mailer, email_method, **ids) = mailer.with(email_method: email_method.to_s, user_id: @user.id, entity_id: @entity.id, **ids).public_send(email_method)

    def call_mail(name, email_method)
      build_mail(CapitalRemittanceMailer, email_method, capital_remittance_id: record(name).capital_remittances.first.id)
    end

    def payment_mail
      payment = CapitalRemittancePayment.where(fund: @funds.first).first
      build_mail(CapitalRemittancePaymentMailer, :notify_capital_remittance_payment, capital_remittance_payment_id: payment.id)
    end

    def payout_mail
      build_mail(CapitalDistributionPaymentsMailer, :send_notification, capital_distribution_payment_id: @funds.first.capital_distribution_payments.first.id)
    end

    def kyc_mail = build_mail(InvestorKycMailer, :kyc_required_reminder, investor_kyc_id: @entity.investor_kycs.first.id)

    def nav_mail
      nav = FundNav.where(fund: @open_fund).order(:nav_date).last
      folio = @open_fund.capital_commitments.find_by!(unit_type: nav.unit_type)
      build_mail(EvergreenMailer, :nav_update, capital_commitment_id: folio.id, fund_nav_id: nav.id)
    end

    # One allotment and one redemption
    def fill_mails
      fills = DealingFill.joins(:dealing_order).where(dealing_orders: { fund_id: @open_fund.id }).includes(:dealing_order)
      redemption, subscription = fills.partition { |fill| fill.dealing_order.redemption? }.map(&:first)
      { contract_note: subscription, redemption_advice: redemption }.compact.map do |email_method, fill|
        build_mail(EvergreenMailer, email_method, dealing_order_id: fill.dealing_order_id, dealing_fill_id: fill.id)
      end
    end
  end
end
