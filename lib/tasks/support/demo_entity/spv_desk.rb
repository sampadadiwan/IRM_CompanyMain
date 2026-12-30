class DemoEntity
  # US SPVs in a demo firm: part of the full seed (SPV=0 leaves them out), or on their own in a demo firm already there:
  # irm:seed_demo_entity ONLY=spvs ENTITY_ID=…
  #
  # The story: Lakefront Storage is an SPV made straight from a template. Northstar Robotics is an opportunity that raised $2 million and was
  # turned into an SPV. Halyard Bio is allocated and locked, waiting for the user to press Create SPV.
  #
  # What is typed in: templates, investors, amounts they ask for, receipts. The app works out the rest: InvestmentOpportunityJob the allocations,
  # SpvFactory and SpvConversionRun the SPVs, their folios and documents, the capital call what each owes. #checks compares the two.
  #
  # Always in dollars, whatever the firm's currency. Safe to run twice: what is there is left as it is, also when the user has converted or undone
  # something since. A second run adds the investor and filing papers (SpvCompliance) once their tables exist.
  class SpvDesk < DemoEntity
    include SpvCompliance

    NEEDS = %i[enable_funds enable_inv_opportunities enable_kycs].freeze

    # Tax numbers nobody can have: the US never issues an SSN that starts with 000 or an EIN that starts with 00
    MEMBERS = {
      harbor: { name: "Harbor Point Ventures LLC", city: "San Francisco", place: %w[US CA], tax_id: "00-0000101", kyc: :verified },
      lena: { name: "Lena Whitmore", city: "New York", place: %w[US NY], tax_id: "000-00-0102", kyc: :verified, individual: true },
      cedar: { name: "Cedar Grove Family Trust", city: "Austin", place: %w[US TX], tax_id: "00-0000103", kyc: :verified },
      marcus: { name: "Marcus Ellison", city: "Miami", place: %w[US FL], tax_id: "000-00-0104", kyc: :verified, individual: true },
      pinehurst: { name: "Pinehurst Retirement Plan", city: "Boston", place: %w[US MA], tax_id: "00-0000105", kyc: :verified },
      oliver: { name: "Oliver Hartwell", city: "London", place: %w[GB], tax_id: "GB-DEMO-0106", kyc: :verified, individual: true },
      nadia: { name: "Nadia Brennan", city: "Seattle", place: %w[US WA], tax_id: "000-00-0107", kyc: :verified, individual: true },
      juniper: { name: "Juniper Row Partners LP", city: "Chicago", place: %w[US IL], tax_id: "00-0000108", kyc: :draft },
      tidewater: { name: "Tidewater Angels LLC", city: "Richmond", place: %w[US VA], tax_id: "00-0000109", kyc: :not_sent }
    }.freeze

    TERMS = { market: "us", formation_state: "DE", default_unit_type: "Member", fund_close_name: "First Close", setup_fee: 0 }.freeze
    TEMPLATES = {
      co_invest: { name: "US co-invest LLC", structure: "llc", exemption: "506b", ic_exemption: "3c1", max_investors: 100, folio_id_prefix: "M-", management_fee: 0, carry: 20 },
      purchasers: { name: "US qualified purchasers, Series LLC", structure: "series_llc", exemption: "506c", ic_exemption: "3c7", max_investors: nil, folio_id_prefix: "QP-",
                    management_fee: 1, carry: 15 },
      old: { name: "US co-invest LLC (2025 terms)", structure: "llc", exemption: "506b", ic_exemption: "3c1", max_investors: 35, folio_id_prefix: "OLD-", management_fee: 2,
             carry: 20, archived: true }
    }.freeze

    # Made from a template. members: what each commits, in dollars. days: before today. outcomes: see FundBook#settle; the others pay on time
    DIRECT = { name: "Lakefront Storage SPV", target: "Lakefront Storage Partners", ein: "00-0000417", template: :purchasers, days: 12,
               members: { harbor: 300_000, nadia: 200_000, cedar: 250_000 },
               call: "Call 1 — Purchase of Lakefront Storage and costs", call_days: 10, due_days: 3, outcomes: {} }.freeze

    # asks: the EOIs in dollars. They come to more than the raise, so the app cuts everyone alike: Harbor Point asks 650,000 and gets 500,000.
    # not_approved: an EOI the firm did not accept; it gets nothing and no commitment
    CONVERTED = { company: "Northstar Robotics", raise: 2_000_000, valuation: 40_000_000, about: "Series B, warehouse robots. The firm leads with a $2 million co-investment.",
                  closed_days: 45, asks: { harbor: 650_000, pinehurst: 520_000, lena: 455_000, cedar: 390_000, marcus: 325_000, oliver: 260_000 }, not_approved: { tidewater: 130_000 },
                  name: "Northstar Robotics SPV", template: :co_invest, days: 40, call: "Call 1 — Purchase of Northstar Robotics and costs", call_days: 38, due_days: 20,
                  outcomes: { cedar: { pay: 0.5 }, marcus: { pay: 0 } } }.freeze
    READY = { company: "Halyard Bio", raise: 1_500_000, valuation: 24_000_000, about: "Series A, blood tests at the bedside. Expressions of interest are allocated and locked.",
              closed_days: 3, asks: { harbor: 600_000, lena: 480_000, nadia: 420_000, juniper: 300_000 }, not_approved: { tidewater: 150_000 }, template: :co_invest }.freeze

    # Word templates for investors' papers. DRAFT and unreviewed, as the files themselves say. Left out when the folder is not there
    PAPERS = Rails.root.join("docs/gtm/us_spv_templates")
    DOCUMENTS = [["Subscription Agreement (DRAFT)", "02_subscription_agreement.docx", "Commitment Template"],
                 ["Capital Call Notice (DRAFT)", "06_capital_call_notice.docx", "Call Template"],
                 ["Distribution Notice (DRAFT)", "07_distribution_notice.docx", "Distribution Template"]].freeze

    ISSUES = [["#{CONVERTED[:name]}, Call 1", "Marcus Ellison has paid nothing and Cedar Grove Family Trust half: both overdue"],
              ["#{READY[:company]} (opportunity)", "ready to convert into an SPV; Juniper Row Partners' KYC is not verified, Tidewater Angels was not accepted"]].freeze

    def self.summary
      "#{TEMPLATES.size} templates; #{DIRECT[:name]}; #{CONVERTED[:company]} (opportunity converted into an SPV); #{READY[:company]} (opportunity ready to convert)"
    end

    def initialize(entity:, execute: false, out: $stdout)
      super(name: entity.name, currency: "USD", execute:, out:)
      @entity = entity
    end

    # ONLY=spvs. Dry run unless execute
    def run
      self.class.refuse_unless_safe!
      say("#{@execute ? 'EXECUTE' : 'DRY RUN'}: US SPVs for #{@entity.name}, entity #{@entity.id}")
      problems = refusals
      raise "Nothing was created. #{problems.join('. ')}" if problems.any?

      print_plan
      return say("DRY RUN — nothing created. Set EXECUTE=1 to add them.") unless @execute

      quietly { build_all }
      print_summary
    rescue StandardError
      # Everything finished before the failure is kept, and found again
      say("FAILED part way. Correct the cause and run the same command again: it goes on with what is missing") if @started
      raise
    end

    def build_all
      @started = true
      switch_on
      @cast = MEMBERS.transform_values { |member| member(member) }
      @templates = TEMPLATES.transform_values { |terms| SpvTemplate.find_or_create_by!(entity: @entity, name: terms[:name]) { |t| t.assign_attributes(**TERMS, **terms) } }
      # Before the SPVs: each copies its template's declaration. Archived terms keep the standard words
      declaration_words(@templates.values.reject(&:archived))
      @direct = direct_spv
      templates_with_papers
      @converted_io = opportunity(CONVERTED)
      @converted = convert(@converted_io)
      @ready_io = opportunity(READY)
      # Before the calls: the app takes no payment from a member who is Blocked for want of answers
      add_eligibility
      [[@direct, DIRECT], [@converted, CONVERTED]].each { |fund, plan| first_call(fund, plan) if fund }
      add_compliance
    end

    def ready_path = "/investment_opportunities/#{@ready_io.id}"

    # [what, ok?]. Each compares the app's figures by another route; none asks for something the user may have changed since
    def checks
      lines = @converted ? SpvConversionLine.where(spv_conversion_id: @converted_io.spv_conversions.completed.select(:id)).includes(:capital_commitment, :expression_of_interest).to_a : []
      [["the firm has the SPV feature", @entity.reload.permissions.enable_spv?],
       *[@direct, @converted].compact.flat_map { |fund| spv_checks(fund.reload) },
       ["every approved allocation of #{CONVERTED[:company]} is one commitment of the same amount",
        @converted.nil? || (lines.any? && lines.all? { |line| line.capital_commitment.committed_amount_cents == line.expression_of_interest.allocation_amount_cents })],
       ["no allocation is above the raise", [@converted_io, @ready_io].all? { |io| io.expression_of_interests.sum(:allocation_amount_cents) <= io.fund_raise_amount_cents }],
       ["#{READY[:company]} can be converted, or has been", @ready_io.spv_conversions.exists? || ready_plan.creatable?],
       *compliance_checks]
    end

    private

    def queue_adapter = DebtFundOnly::SilentAdapter.new(->(_) {})

    # Whatever would make this unsafe or half done, before the first record
    def refusals
      setting = @entity.entity_setting
      off = NEEDS.reject { |flag| @entity.permissions.set?(flag) }
      strangers = MEMBERS.values.pluck(:name).select { |name| (known = @entity.investors.find_by(investor_name: name)) && known.primary_email != seed_email(name) }
      [("#{@entity.name} is not a sandboxed test firm" unless setting&.sandbox && setting.test_account),
       ("Switched off for the firm: #{off.join(', ')}" if off.any?),
       ("It has no company admin who can see funds and opportunities" unless admin),
       ("It has no active approver who can see funds" unless approver),
       ("The firm has its own investor called #{strangers.to_sentence}" if strangers.any?),
       DemoEntity.live_connections_refusal(@entity)].compact
    end

    def staff = @staff ||= User.where(entity_id: @entity.id, active: true).order(:id).to_a
    def admin = @admin ||= staff.find { |user| user.has_cached_role?(:company_admin) && user.enable_funds && user.enable_inv_opportunities }
    def approver = @approver ||= staff.find { |user| user.has_cached_role?(:approver) && user.enable_funds }

    # What CapHive support's switch does. The people are read again: they remember their firm as it was
    def switch_on
      unless @entity.permissions.enable_spv?
        @entity.permissions.set(:enable_spv)
        @entity.save!(validate: false)
        say("  SPVs switched on for the firm")
      end
      @staff = @admin = @approver = nil
    end

    # ---------- Investors ----------

    # [investor, KYC, the person who signs in for the investor]
    def member(story)
      investor = @entity.investors.find_by(investor_name: story[:name])
      unless investor
        # All or nothing: a second run recognises an investor by the first of these records
        ActiveRecord::Base.transaction { create_investor(story.merge(residency: story[:place].first == "US" && !firm_in_india? ? "domestic" : "foreign")) }
        investor = @investors.fetch(story[:name])
      end
      { investor:, kyc: InvestorKyc.where(entity_id: @entity.id, investor_id: investor.id).order(:id).first,
        user: InvestorAccess.where(entity_id: @entity.id, investor_id: investor.id).order(:id).first&.user, story: }
    end

    def firm_in_india? = @entity.currency == "INR"

    def tax_number(story, _digest) = { PAN: story[:tax_id] }

    # ---------- SPVs ----------

    # New SPV, as the screen does it, and its commitments: all or nothing
    def direct_spv
      known = spv(DIRECT[:name])
      return known if known

      fund = nil
      DeferJobsToCommit.during do
        ActiveRecord::Base.transaction do
          result = SpvFactory.call(template: @templates[DIRECT[:template]], name: DIRECT[:name], currency: "USD", user: admin, target_company: DIRECT[:target], ein: DIRECT[:ein])
          raise "#{DIRECT[:name]}: #{result.errors.to_sentence}" unless result.success?

          fund = result.fund
          book = spv_book(fund)
          setting = fund.spv_setting
          DIRECT[:members].each do |key, dollars|
            book.commit(nil, investor: @cast[key][:investor], kyc: @cast[key][:kyc], amount_cents: dollars * 100, date: @today - DIRECT[:days],
                             close: setting.fund_close_name, unit: setting.default_unit_type, currency: "USD")
          end
        end
      end
      say("  #{fund.name}: fund #{fund.id}, #{DIRECT[:members].size} commitments")
      fund
    end

    def spv(name) = @entity.funds.where(vehicle_type: "spv", snapshot: false).find_by(name:)
    def spv_book(fund) = FundBook.new(entity: @entity, market:, maker: admin, approver:, say: method(:say)).adopt(fund)

    # The Word templates go on the SPV made by hand; the co-invest template copies them into every SPV made from it
    def templates_with_papers
      return if @templates[:co_invest].source_fund_id || !PAPERS.exist?

      DOCUMENTS.each do |name, file, tag|
        next if @direct.documents.exists?(name:)

        PAPERS.join(file).open("rb") do |io|
          Document.create!(entity: @entity, owner: @direct, user: admin, name:, owner_tag: tag, template: true, orignal: true, send_email: false, require_kyc_verified: true,
                           folder: @direct.document_folder, file: io)
        end
      end
      @templates[:co_invest].update!(source_fund: @direct)
    end

    # The opportunity with its EOIs approved, allocated and locked, the way the firm does it
    def opportunity(plan)
      known = InvestmentOpportunity.find_by(entity_id: @entity.id, company_name: plan[:company])
      return known if known

      io = nil
      ActiveRecord::Base.transaction do
        io = InvestmentOpportunity.create!(entity: @entity, company_name: plan[:company], currency: "USD", fund_raise_amount_cents: plan[:raise] * 100, min_ticket_size_cents: 100_000 * 100,
                                           valuation_cents: plan[:valuation] * 100, last_date: @today - plan[:closed_days], tag_list: "SPV", details: "#{plan[:about]} #{NOTE}")
        plan[:asks].each { |key, dollars| run_eoi(EoiApprove, eoi(io, key, dollars, verified: true)) }
        plan[:not_approved].each { |key, dollars| eoi(io, key, dollars, verified: false) }
        InvestmentOpportunityJob.perform_now(io.id)
        io.reload.update!(lock_eoi: true, lock_allocations: true)
      end
      allocated = io.expression_of_interests.sum(:allocation_amount_cents)
      raise "#{plan[:company]}: #{allocated} cents allocated of #{io.fund_raise_amount_cents}" unless allocated == io.fund_raise_amount_cents

      say("  Opportunity #{io.id} #{io.company_name}: #{plan[:asks].size} investors allocated #{market.money(allocated)}")
      io
    end

    # Sent by the investor
    def eoi(io, key, dollars, verified:)
      investor, kyc, user = @cast[key].values_at(:investor, :kyc, :user)
      run_eoi(EoiCreate, ExpressionOfInterest.new(investment_opportunity: io, entity: @entity, investor:, eoi_entity: investor.investor_entity, user:, investor_kyc: kyc,
                                                  investor_name: investor.investor_name, investor_email: user.email, amount_cents: dollars * 100, verified:))
    end

    def run_eoi(service, eoi)
      result = service.call(expression_of_interest: eoi)
      raise "EOI of #{eoi.investor_name}: #{result[:errors]}" unless result.success?

      eoi
    end

    # Create SPV, run at once instead of in the background. One that was made and undone is the user's doing: left alone
    def convert(io)
      made = io.spv_conversions.where(status: %w[completed undone]).order(:id).last
      return (made.fund if made.completed? && made.fund && !made.fund.deleted?) if made

      # Left by a run that was stopped, or new
      conversion = io.spv_conversions.pending.last ||
                   SpvConversion.create!(entity: @entity, investment_opportunity: io, active_io_id: io.id, user: admin, spv_template: @templates[CONVERTED[:template]],
                                         fund_name: CONVERTED[:name], commitment_date: @today - CONVERTED[:days])
      raise "#{io.company_name} was not converted: #{conversion.reload.error_message}" unless SpvConversionRun.call(conversion)

      say("  #{conversion.fund_name}: fund #{conversion.fund_id}, #{conversion.spv_conversion_lines.count} commitments from the opportunity")
      conversion.fund
    end

    # An SPV asks for all the money at once. Not repeated: a second run must not touch what the user has done with the call
    def first_call(fund, plan)
      return if fund.capital_calls.exists?

      book = spv_book(fund)
      call = book.call(plan[:call], pct: 100, call_date: @today - plan[:call_days], due_date: @today - plan[:due_days], closes: [fund.spv_setting.fund_close_name])
      folios = book.folios.values.index_by(&:investor_id)
      book.settle(call, plan[:outcomes].transform_keys { |key| folios.fetch(@cast[key][:investor].id).folio_id })
      book.issue_units
    end

    # ---------- Reading back ----------

    def spv_checks(fund)
      payments = CapitalRemittancePayment.where(fund_id: fund.id, capital_remittance_id: fund.capital_remittances.verified.select(:id)).sum(:amount_cents)
      committed = fund.capital_commitments.sum(:committed_amount_cents)
      [["member shares add up to 100%", (fund.capital_commitments.sum(:percentage) - 100).abs < 0.001],
       ["the fund's committed total equals its commitments (#{market.money(committed)})", fund.committed_amount_cents == committed],
       ["the fund's collected total equals the verified receipts (#{market.money(payments)})", fund.collected_amount_cents == payments],
       ["the fund's called total equals what each member was asked for", fund.call_amount_cents == fund.capital_remittances.sum(:call_amount_cents)]]
        .map { |what, ok| ["#{fund.name}: #{what}", ok] }
    end

    def ready_plan
      SpvConversionPlan.build(io: @ready_io, template: @templates[READY[:template]], fund_name: "#{READY[:company]} SPV", commitment_date: @today)
    end

    def print_plan
      say("  SPV feature: #{@entity.permissions.enable_spv? ? 'on already' : 'to be switched on'}. Done as #{admin.full_name}, calls approved by #{approver.full_name}")
      there = ->(found) { found ? "there already" : "to be added" }
      MEMBERS.each_value { |story| say("  Investor #{story[:name]}, #{story[:city]}: #{there.call(@entity.investors.exists?(investor_name: story[:name]))}") }
      TEMPLATES.each_value { |terms| say("  SPV template #{terms[:name]}: #{there.call(SpvTemplate.exists?(entity_id: @entity.id, name: terms[:name]))}") }
      say("  SPV #{DIRECT[:name]}, #{market.money(DIRECT[:members].values.sum * 100)} from #{DIRECT[:members].size} members, one call, paid: #{there.call(spv(DIRECT[:name]))}")
      [[CONVERTED, "converted into #{CONVERTED[:name]}, one call, partly paid"], [READY, "allocated and locked, for you to convert"]].each do |plan, what|
        found = InvestmentOpportunity.exists?(entity_id: @entity.id, company_name: plan[:company])
        say("  Opportunity #{plan[:company]}, raise #{market.money(plan[:raise] * 100)}, #{plan[:asks].size + plan[:not_approved].size} EOIs, #{what}: #{there.call(found)}")
      end
      left_out.each { |what| say("  Left out: #{what}") }
    end

    def print_summary
      say("\nDone: #{@entity.name}")
      say("  SPVs: /spvs   SPV templates: /spv_templates")
      [@direct, @converted].compact.each { |fund| say("  #{fund.name}: /funds/#{fund.id}") }
      say("  Ready to convert: #{ready_path}")
      left_out.each { |what| say("  Left out: #{what}") }
      say("  Checks:")
      print_checks(checks)
    end
  end
end
