# frozen_string_literal: true

# Manual compliance duties not yet done: overdue is high, due within 2 days is medium. Always live. The duty's human name comes from
# its pack version (ComplianceDuty#name), so the pack and version are loaded with the (few) rows.
module JarvisBrief
  class ComplianceDuties
    SOON_DAYS = 2
    LIMIT = 20

    def self.call(ctx) = new(ctx).call

    def initialize(ctx) = @ctx = ctx

    def call
      duties = @ctx.duties.where(due_on: ..(@ctx.today + SOON_DAYS)).order(:due_on).limit(LIMIT)
                   .includes(fund_compliance_pack: %i[fund compliance_pack_version]).to_a
      duties.each do |duty|
        overdue = duty.due_on < @ctx.today
        text = "#{duty.name} for #{duty.fund_compliance_pack&.fund&.name} #{overdue ? 'was due' : 'is due'} #{@ctx.date(duty.due_on)} and is not done."
        @ctx.flag(overdue ? "high" : "medium", "Needs you", text, short: "#{duty.name} #{overdue ? 'is overdue' : 'is due soon'}",
                                                                  actions: [["Open duties", @ctx.paths.compliance_duties_path]], key: "duty:#{duty.id}")
      end
      @ctx.ask("What compliance duties are overdue?") if duties.any? { |duty| duty.due_on < @ctx.today }
    end
  end
end
