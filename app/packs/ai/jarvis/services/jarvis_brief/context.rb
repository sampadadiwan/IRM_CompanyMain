# frozen_string_literal: true

# What every section of the brief shares: who it is for, the dates it works from, and the places it drops flags, tiles and table rows.
# Sections only say what they saw; JarvisBrief puts it in order. Everything goes through the user's own Pundit scope (`scoped`), so a
# record the user cannot open is never listed or counted. Read only.
module JarvisBrief
  class Context
    YEARS_BACK = 3

    attr_reader :user, :today, :now, :marker, :window_start, :window, :flags, :shorts, :tiles, :tables, :asks, :more_asks, :amounts

    def initialize(user, window)
      @user = user
      @window = window
      @now = Time.current
      @today = @now.to_date
      @marker = JarvisBriefingInbox.since_for(user)
      # "week" keeps a second brief from saying nothing changed; "last_brief" is the existing marker (owner, 19 Dec 2026)
      @window_start = week? ? @now - 7.days : @marker
      @flags = []
      @shorts = []
      @tiles = {}
      @tables = {}
      @asks = []
      @more_asks = []
      @amounts = {}
    end

    def week? = window == "week"

    def scoped(model) = Pundit.policy_scope!(user, model)

    def paths = Rails.application.routes.url_helpers

    # The outbox is the firm's own switch; "Draft reminders" is only offered when it is on (JarvisToolAllowlist)
    def outbox? = (user.entity&.permissions&.enable_agent_outbox? && JarvisChanges.on?(user.entity)) || false

    # After the user's marker: the one thing the week window marks as new
    def new_since_marker?(time) = week? && time.present? && time > marker

    # Every amount the brief shows is also kept with its exact value: read_briefing swaps the shown text for the firm's spoken words, and the
    # turn's figure check finds what Jarvis said among them (owner, Dec 19, 2026: "205 crore" read as "two hundred five point zero eight")
    def money(cents, currency)
      amount = cents.to_d / 100
      text = JarvisReviewFormat.money(amount, currency)
      amounts[text] ||= [amount, currency.presence || "INR"]
      text
    end

    delegate :date, to: :JarvisReviewFormat

    # @param short [String] the few words the verdict and the spoken line use for this flag
    # @param actions [Array<Array(String, String)>] [label, app path], at most 2
    def flag(severity, section, text, short:, kind: "issue", who: "fund", actions: [], key: nil, new: false)
      raise ArgumentError, "severity" unless JarvisReviewPack::Sheet::SEVERITIES.include?(severity)

      buttons = Array(actions).first(2).map { |label, path| { "label" => label.to_s, "path" => path.to_s } }
      entry = { "id" => "g#{flags.size + 1}", "severity" => severity, "section" => section, "text" => text, "kind" => kind, "who" => who,
                "actions" => buttons, "key" => key }.compact
      entry["new"] = true if new
      flags << entry
      shorts << short
    end

    def tile(key, label, value, sub: nil, tone: "neutral")
      tiles[key] = [label, value, { sub:, tone: }]
    end

    # @param rows [Array<Array(Object, Hash)>] [sort key, {cells:, link:, tone:}]
    def table(key, title, columns, rows)
      tables[key] = { title:, columns:, rows: } if rows.any?
    end

    # @param extra [Boolean] a further question about something already asked about: offered only if there is room after every section's own
    def ask(question, extra: false) = (extra ? more_asks : asks) << question.to_s.truncate(80)

    # "₹3.00 cr" per currency, joined when a firm holds funds in two currencies
    def money_by_currency(cents_by_currency)
      cents_by_currency.reject { |_, cents| cents.to_d.zero? }.map { |currency, cents| money(cents, currency) }.to_sentence
    end

    # Duties carry no fund_id, so the policy scope alone shows every fund of the firm; keep only funds the user can open
    def duties
      scoped(ComplianceDuty).not_done.where(fund_compliance_pack_id: FundCompliancePack.where(fund_id: ComplianceAccess.fund_ids(user)).select(:id))
    end

    # Side letter obligations and compliance items by date, overdue and coming up (FundDeadlines: the user's own scopes and module switches).
    # YEARS_BACK is how far back an unmet one is still looked for.
    def deadlines
      @deadlines ||= FundDeadlines.new(user, sources: %w[side_letters compliance]).between(today - YEARS_BACK.years, today + ComingUp::DAYS)
    end

    def deadline_path(deadline)
      deadline.kind == :obligation ? paths.side_letter_obligation_path(deadline.record) : paths.compliance_register_item_path(deadline.record)
    end

    # Remittances still owed on approved calls past their due date: the one meaning of "late" (CapitalRemittance.late), as the user
    def late_remittances = scoped(CapitalRemittance).late.unscope(:order)

    # @return [Hash{Integer => BigDecimal}] capital_call_id => cents still owed
    def late_cents_by_call = @late_cents_by_call ||= CapitalRemittance.outstanding_cents_by_call(late_remittances)

    # Money that ARRIVED inside the window. This week: by the day it was paid. Since the last brief: entered since then, and paid no more
    # than BACKDATE_DAYS before it, so yesterday's receipt keyed in this morning is news and last year's is not (that is DataIssues').
    def money_in
      paid = scoped(CapitalRemittancePayment)
      return paid.where(payment_date: window_start.to_date..today) if week?

      paid.where(created_at: window_start.., payment_date: (window_start.to_date - JarvisBriefingKinds::BACKDATE_DAYS)..today)
    end

    # The newest of money_in, only the columns a row needs
    def arrived
      @arrived ||= money_in.order(payment_date: :desc, created_at: :desc).limit(200)
                           .select(:id, :created_at, :payment_date, :amount_cents, :fund_id, :capital_remittance_id)
                           .includes(:fund, capital_remittance: %i[investor capital_call]).to_a
    end

    # The newest payments ENTERED inside the window, whatever day they were paid (DataIssues looks for backdated ones), only the columns a row needs
    # (capital_remittance_payments is large)
    def payments
      @payments ||= scoped(CapitalRemittancePayment).where(created_at: window_start..).order(created_at: :desc).limit(200)
                                                    .select(:id, :created_at, :payment_date, :amount_cents, :fund_id, :capital_remittance_id)
                                                    .includes(:fund, capital_remittance: %i[investor capital_call]).to_a
    end
  end
end
