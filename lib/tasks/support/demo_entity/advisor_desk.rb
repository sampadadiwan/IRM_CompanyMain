class DemoEntity
  # Adds investor advisors to a demo firm that is already there: irm:seed_demo_entity ONLY=advisors ENTITY_ID=…
  #
  # Why: "which advisor onboarded how many" has no answer in a firm without advisors. Four people from two made-up advisory firms cover what the
  # counts can get wrong: one who onboarded investors herself, one the fund's staff added, an investor with two advisors, an investor whose KYC was
  # never sent, one whose KYC waits for the fund, one whose KYC has expired, and an advisor who may onboard and has not.
  # Silverline, Bharat and the others keep no advisor on purpose: "who is Silverline's advisor?" must be answered with "none".
  #
  # Only new rows are made, through the same operation as Add Investor Advisor. No commitment, KYC or onboarding flag is touched. Safe to run
  # twice: a person, link or permission that is there is left alone. Only for a sandboxed test firm, never production or its copy.
  class AdvisorDesk < DemoEntity
    FIRMS = { harbour: "Harbour Lane Wealth", crestline: "Crestline Family Advisors" }.freeze
    PEOPLE = { rohan: ["Rohan", "Mehra", :harbour], farah: ["Farah", "Qureshi", :harbour], leela: ["Leela", "Thomas", :crestline], dev: ["Dev", "Malik", :crestline] }.freeze
    # Advisor, investor, fund, who made the link, then the quarter (0 this one, -1 the one before) and the days into it
    LINKS = [[:rohan, "Kapoor Family Trust", :open, :self, -1, 20], [:rohan, "Mehta Holdings Pvt Ltd", :open, :self, -1, 45],
             [:rohan, "Sundaram Investments LLP", :open, :self, 0, 12], [:leela, "Vikram Bose", :one, :self, -1, 60],
             [:leela, "Nilgiri Holdings Pvt Ltd", :one, :self, 0, 30], [:farah, "Sundaram Investments LLP", :open, :staff, 0, 40],
             [:farah, "Coromandel Capital LLP", :one, :staff, 0, 35], [:farah, "Iyer Family Office", :one, :staff, -1, 30]].freeze
    # Who holds the Onboard permission. Dev has it and has brought nobody
    ONBOARD = { rohan: :open, leela: :one, dev: :one }.freeze

    FUND_NAMES = { one: "Fund I", open: "Open-ended Fund" }.freeze

    # links and onboard: as LINKS and ONBOARD, for a firm with a story of its own (see Setup)
    def initialize(entity:, execute: false, out: $stdout, links: LINKS, onboard: ONBOARD)
      super(name: entity.name, currency: entity.currency, execute:, out:)
      @entity = entity
      @links = links
      @onboard = onboard
    end

    # Dry run unless execute
    def run
      self.class.refuse_unless_safe!
      say("#{@execute ? 'EXECUTE' : 'DRY RUN'}: investor advisors for #{@entity.name}, entity #{@entity.id}")
      problems = refusals
      raise "Nothing was created. #{problems.join('. ')}" if problems.any?

      print_links
      return say("DRY RUN — nothing created. Set EXECUTE=1 to add them.") unless @execute

      # All or nothing, with mail off and nothing sent to a phone
      quietly { ActiveRecord::Base.transaction { build } }
      say("Done. See /funds/#{funds[:one].id}/advisor_kyc_status and /funds/#{funds[:one].id}/onboarding_partners")
    end

    private

    # In-app notices are made, but nothing leaves for a phone (DebtFundOnly's adapter)
    def queue_adapter = DebtFundOnly::SilentAdapter.new(->(_) {})

    # Whatever would make this unsafe or half done, before the first record
    def refusals
      setting = @entity.entity_setting
      [("#{@entity.name} is not a sandboxed test firm" unless setting&.sandbox && setting.test_account),
       ("It has no company admin to act for the fund" if staff.nil?),
       *FUND_NAMES.keys.filter_map { |key| "Fund not found: #{fund_name(key)}" if funds[key].nil? },
       *(@links.map(&:second).uniq - stakeholders.keys).map { |name| "Investor not found: #{name}" }].compact
    end

    def fund_name(key) = "#{@entity.name} #{FUND_NAMES.fetch(key)}"
    def funds = @funds ||= FUND_NAMES.keys.index_with { |key| @entity.funds.find_by(name: fund_name(key)) }
    def stakeholders = @stakeholders ||= @entity.investors.where(investor_name: @links.map(&:second)).index_by(&:investor_name)
    def staff = @staff ||= User.where(entity_id: @entity.id, active: true).order(:id).detect { |user| user.has_cached_role?(:company_admin) }

    # Stable, so a second run finds the same people; example.com has no mailboxes
    def email(key) = "advisor+#{key}.#{@entity.id}@example.com"

    def linked_on(quarter, days) = [(@today.beginning_of_quarter + (quarter * 3).months + days.days), @today].min

    def print_links
      @links.each do |key, investor, fund, by, quarter, days|
        say("  #{PEOPLE[key].first(2).join(' ')} → #{investor}, #{FUND_NAMES[fund]}, #{by == :self ? 'onboarded by the advisor' : 'linked by staff'}, #{linked_on(quarter, days).iso8601}")
      end
      @onboard.each { |key, fund| say("  #{PEOPLE[key].first(2).join(' ')} may onboard into #{FUND_NAMES[fund]}") }
    end

    def build
      @advisors = PEOPLE.keys.index_with { |key| advisor(key) }
      @links.each { |link| add_link(*link) }
      @onboard.each { |key, fund| allow_onboarding(@advisors[key], funds[fund]) }
    end

    # The person and their advisory firm, by the operations Add Investor Advisor uses for somebody new
    def advisor(key)
      first_name, last_name, firm = PEOPLE[key]
      result = CreateInvestorAdvisorEntity.call(name: FIRMS[firm], primary_email: "#{firm}.#{@entity.id}@example.com")
      raise "#{FIRMS[firm]}: #{result[:errors]}" unless result.success?

      person = FetchOrCreateUser.call(email: email(key), first_name:, last_name:, entity_id: result[:entity].id, role: :investor_advisor)
      raise "#{email(key)}: #{person[:errors]}" unless person.success?

      # Nobody is messaged
      person[:user].update_columns(whatsapp_enabled: false)
      person[:user]
    end

    def add_link(key, investor_name, fund_key, made_by, quarter, days)
      user = @advisors[key]
      investor = stakeholders[investor_name]
      fund = funds[fund_key]
      return say("  there already: #{user.full_name} → #{investor_name}") if AccessRight.exists?(owner: fund, user_id: user.id, entity_id: investor.investor_entity_id)

      # The acting user is what tells "onboarded" from "linked" afterwards
      link = InvestorAdvisor.build_for_folio(investor:, fund:, email: user.email, acting_user: made_by == :self ? user : staff)
      result = AddFolioInvestorAdvisor.call(investor_advisor: link, investor:, fund:, params: { investor_advisor: {} })
      raise "#{user.full_name} → #{investor_name}: #{result[:errors]}" unless result.success?

      # Only the three rows made just now are dated back, so that quarters can be compared
      day = linked_on(quarter, days).in_time_zone + 11.hours
      result[:investor_access].update_columns(whatsapp_enabled: false)
      [result[:investor_advisor], result[:access_right], result[:investor_access]].each { |row| row.update_columns(created_at: day) }
      say("  added: #{user.full_name} → #{investor_name}")
    end

    # As the fund's Onboarding Partners screen does it: a right of the fund's own firm naming the person
    def allow_onboarding(user, fund)
      grant = AccessRight.find_or_initialize_by(owner: fund, entity_id: @entity.id, user_id: user.id)
      return if grant.persisted? && grant.permissions.set?(:onboard)

      grant.access_type ||= "Fund"
      grant.granted_by ||= staff
      grant.permissions.set(:onboard)
      grant.save!
      say("  #{user.full_name} may onboard into #{fund.name}")
    end
  end
end
