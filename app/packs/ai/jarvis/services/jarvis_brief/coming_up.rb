# frozen_string_literal: true

# "Coming up - next 7 days": calls due, distributions dated, KYCs expiring, compliance duties, side letter obligations and register items
# due, and the user's calendar events, in date order. Always live. Every source is limited; the tile counts the rows listed.
module JarvisBrief
  class ComingUp
    DAYS = 7
    LIMIT = 10
    COLUMNS = ["Date", "What", "Fund", { label: "Amount", num: true }, "Comment"].freeze

    def self.call(ctx) = new(ctx).call

    def initialize(ctx) = @ctx = ctx

    def call
      rows = calls + distributions + kycs + duties + deadlines + events
      @ctx.table(:coming_up, "Coming up - next #{DAYS} days", COLUMNS, rows.sort_by(&:first).map(&:last))
      return if rows.empty?

      @ctx.tile(:due, "Due in the next #{DAYS} days", rows.size.to_s, tone: "neutral")
      @ctx.ask("What's due next week?")
    end

    private

    def window = @ctx.today..(@ctx.today + DAYS)

    def row(date, what, fund, amount, comment, link, sort_time = date)
      [sort_time.to_time, { cells: [@ctx.date(date), what, fund.to_s, amount.to_s, comment.to_s], link: }]
    end

    def calls
      calls = @ctx.scoped(CapitalCall).where(due_date: window).where("capital_calls.collected_amount_cents < capital_calls.call_amount_cents").order(:due_date).limit(LIMIT).includes(:fund).to_a
      # Money received and waiting to be verified is not outstanding (the same rule as the overdue calls)
      owed = calls.empty? ? {} : CapitalRemittance.outstanding_cents_by_call(@ctx.scoped(CapitalRemittance).where(capital_call_id: calls.map(&:id)))
      calls.filter_map do |call|
        left = owed.fetch(call.id) { call.call_amount_cents - call.collected_amount_cents }
        next unless left.to_d.positive?

        # Due within the week and not approved: no investor has been asked for the money yet
        row(call.due_date, "#{call.name} due", call.fund&.name, @ctx.money(left, call.fund&.currency), call.approved ? "outstanding" : "not approved yet",
            @ctx.paths.capital_call_path(call))
      end
    end

    def distributions
      @ctx.scoped(CapitalDistribution).where(distribution_date: window).order(:distribution_date).limit(LIMIT).includes(:fund).map do |dist|
        row(dist.distribution_date, "#{dist.title.presence || 'Distribution'} dated", dist.fund&.name, @ctx.money(dist.gross_amount_cents, dist.fund&.currency), "",
            @ctx.paths.capital_distribution_path(dist))
      end
    end

    def kycs
      @ctx.scoped(InvestorKyc).where(expiry_date: window).order(:expiry_date).limit(LIMIT).pluck(:id, :full_name, :expiry_date).map do |id, name, expiry|
        row(expiry, "#{name} KYC expires", nil, nil, "renew before it lapses", @ctx.paths.investor_kyc_path(id))
      end
    end

    def duties
      @ctx.duties.where(due_on: window).order(:due_on).limit(LIMIT).includes(fund_compliance_pack: %i[fund compliance_pack_version]).map do |duty|
        row(duty.due_on, "#{duty.name} due", duty.fund_compliance_pack&.fund&.name, nil, "compliance duty", @ctx.paths.compliance_duties_path)
      end
    end

    # Obligations and register items still ahead; the duties in the same list have their own rows above
    def deadlines
      ahead = @ctx.deadlines.reject { |deadline| deadline.overdue? || deadline.kind == :compliance_duty }
      ahead.first(LIMIT).map do |deadline|
        comment = deadline.kind == :obligation ? ["side letter", deadline.detail.presence].compact.join(", ") : "compliance register, fix by"
        row(deadline.date, deadline.name.to_s.truncate(80), deadline.fund&.name, nil, comment, @ctx.deadline_path(deadline))
      end
    end

    def events
      @ctx.scoped(Event).involving(@ctx.user).where(start_time: @ctx.now..(@ctx.now + DAYS.days)).order(:start_time).limit(LIMIT).map do |event|
        row(event.start_time.to_date, event.title, nil, nil, event.all_day ? "all day" : event.start_time.strftime("%H:%M"), @ctx.paths.event_path(event), event.start_time)
      end
    end
  end
end
