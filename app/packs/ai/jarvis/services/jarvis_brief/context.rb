# frozen_string_literal: true

# What every section of the brief shares: who it is for, the dates it works from, and the places it drops flags, tiles and table rows.
# Sections only say what they saw; JarvisBrief puts it in order. Everything goes through the user's own Pundit scope (`scoped`), so a
# record the user cannot open is never listed or counted. Read only.
module JarvisBrief
  class Context
    attr_reader :user, :today, :now, :marker, :window_start, :window, :flags, :shorts, :tiles, :tables, :asks, :amounts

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
      @amounts = {}
    end

    def week? = window == "week"

    def scoped(model) = Pundit.policy_scope!(user, model)

    def paths = Rails.application.routes.url_helpers

    # The outbox is the firm's own switch; "Draft reminders" is only offered when it is on (JarvisToolAllowlist)
    def outbox? = user.entity&.permissions&.enable_agent_outbox? || false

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

    def ask(question) = asks << question.to_s.truncate(80)

    # "₹3.00 cr" per currency, joined when a firm holds funds in two currencies
    def money_by_currency(cents_by_currency)
      cents_by_currency.reject { |_, cents| cents.to_d.zero? }.map { |currency, cents| money(cents, currency) }.to_sentence
    end

    # Duties carry no fund_id, so the policy scope alone shows every fund of the firm; keep only funds the user can open
    def duties
      scoped(ComplianceDuty).not_done.where(fund_compliance_pack_id: FundCompliancePack.where(fund_id: ComplianceAccess.fund_ids(user)).select(:id))
    end

    # The newest payments entered inside the window, only the columns a row needs (capital_remittance_payments is large)
    def payments
      @payments ||= scoped(CapitalRemittancePayment).where(created_at: window_start..).order(created_at: :desc).limit(200)
                                                    .select(:id, :created_at, :payment_date, :amount_cents, :fund_id, :capital_remittance_id)
                                                    .includes(:fund, capital_remittance: %i[investor capital_call]).to_a
    end
  end
end
