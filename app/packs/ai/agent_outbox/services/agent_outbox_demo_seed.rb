# frozen_string_literal: true

# `rake jarvis:seed_outbox_demo` (add-jarvis-outbox task 1.8): tops the made-up Demo Capital firm (JarvisDemoSeed) up for the Outbox
# demo "Send five, hold Bluepeak" - the outbox switch on, Call 4 approved with its notices sent so reminders are possible, an
# approved contact for each late investor (so a reminder has someone to reach), and three pending KYCs to remind. Safe to run
# twice: everything is found before it is created. Refuses in production and on the production-data copy, like its parent.
#
# Deviation recorded in design.md (Changed during the build): JarvisDemoSeed belongs to the console build, so the Outbox's own
# top-up lives here and is run after `rake jarvis:seed_demo`; the feature scenarios build their own data and do not use the seed.
class AgentOutboxDemoSeed
  PENDING_KYCS = ["Rohan Desai", "Leela Menon", "Farhan Ali"].freeze

  class << self
    # @return [String] what was prepared
    def call
      JarvisDemoSeed.refuse_unless_safe!
      new.seed
      "Demo Capital is ready for the outbox demo"
    end
  end

  def seed
    ActiveRecord::Base.transaction do
      @entity = Entity.find_by!(name: JarvisDemoSeed::FIRM)
      @entity.permissions.set(:enable_agent_outbox)
      @entity.save!(validate: false)
      call4 = CapitalCall.joins(:fund).find_by!(name: "Call 4", funds: { entity_id: @entity.id })
      call4.update_columns(approved: true, send_call_notice_flag: true)
      call4.capital_remittances.update_all(notification_sent: true)
      call4.capital_remittances.includes(:investor).find_each { |remittance| contact_for(remittance.investor) }
      PENDING_KYCS.each { |name| pending_kyc(name) }
    end
  end

  private

  def contact_for(investor)
    return if InvestorAccess.exists?(investor_id: investor.id, approved: true)

    first = investor.investor_name.split.first
    email = "#{investor.investor_name.parameterize}@demo-capital.example"
    user = User.find_by(email:) || FactoryBot.create(:user, entity: investor.investor_entity, first_name: first, last_name: "Contact", email:).tap { |u| u.add_role(:investor) }
    InvestorAccess.create!(entity: @entity, investor:, user:, email:, first_name: first, last_name: "Contact", approved: true, email_enabled: true)
  end

  def pending_kyc(name)
    investor = Investor.find_by(entity_id: @entity.id, investor_name: name) ||
               FactoryBot.create(:investor, entity: @entity, investor_name: name, investor_entity: FactoryBot.create(:entity, entity_type: "Investor", name: "#{name} Family"))
    contact_for(investor)
    return if InvestorKyc.exists?(entity_id: @entity.id, investor_id: investor.id)

    kyc = FactoryBot.build(:investor_kyc, entity: @entity, investor:, full_name: name)
    kyc.save!(validate: false)
    kyc.update_columns(verified: false, submission_status: "link_sent", completed_by_investor: false)
  end
end
