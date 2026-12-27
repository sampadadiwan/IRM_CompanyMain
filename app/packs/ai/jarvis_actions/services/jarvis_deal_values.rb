# frozen_string_literal: true

# What the deal actions share: finding the deal, the investor in it and one of their steps, by the names on the deal's board.
# A deal's steps belong to the deal ("template" steps); each investor has their own copy, and deal_activity_id points at the deal's.
module JarvisDealValues
  DEAL = JarvisAction::Field.new(name: "deal_id", type: "id", label: "Deal", about: "the deal's id from list_deals, or \"step 1\" when that step creates it", required: true)
  DEAL_INVESTOR = JarvisAction::Field.new(name: "deal_investor_id", type: "id", label: "Investor in the deal", about: "the row's id from list_deal_pipeline", required: true)

  def self.included(action) = action.define_singleton_method(:offered_to?, &:enable_deals)

  private

  def deal = defined?(@deal) ? @deal : (@deal = find_record("deal_id", Deal))

  def deal_problem
    return "That deal was not found, or you can't open it." unless deal

    "You can't change #{deal.name}." unless policy_allows?(deal, promised?("deal_id") ? :create? : :update?)
  end

  # One investor in a deal, by the id the pipeline lookup gives: a stakeholder's own id could be another investor's row
  def deal_investor = defined?(@deal_investor) ? @deal_investor : (@deal_investor = find_record("deal_investor_id", DealInvestor))

  def deal_investor_problem
    return "Their steps are made in the background once they are added, so change them in a second plan." if from_step?("deal_investor_id")
    return "That investor was not found in a deal, or you can't open it. Find them with list_deal_pipeline." unless deal_investor
    return "You can't change #{who} in #{deal.name}." unless policy_allows?(deal_investor, :update?)

    "#{who} has no steps in #{deal.name} yet." if steps.empty?
  end

  def who = deal_investor.investor_name

  # The investor's own copies, in order
  def steps = @steps ||= deal_investor.deal_activities.where.not(status: "Template").reorder(:sequence, :id).to_a

  def step_named(title) = steps.find { |step| step.title.casecmp?(title.to_s) }

  def current_step = steps.find { |step| step.template_id == deal_investor.deal_activity_id }

  MOVED_IN_PLAN = "An earlier step of this plan already moves that investor, or marks one of their steps done. Do this in a second plan, once that is done."
  private_constant :MOVED_IN_PLAN

  # What this step's card says depends on where that one leaves them
  def moved_in_plan?
    earlier_change("move_deal_stage", "update_deal_activity") do |action|
      action.inputs["deal_investor_id"] == inputs["deal_investor_id"] && (action.is_a?(JarvisMoveDealStage) || action.inputs["done"])
    end.present?
  end

  # What moving an investor on to a step sets off (PerformActivityAction)
  def arrival_notes(step)
    [*tasks_note(step), *emailed(step)]
  end

  def tasks_note(step)
    tasks = step.tasks_csv.to_s.split(/[,\n]/).map(&:strip).compact_blank.uniq
    [("#{count_of(tasks.size, 'task')} of that step #{tasks.one? ? 'is' : 'are'} given to you: #{names(tasks)}." if tasks.any?)].compact
  end

  # A step can need a document before it is done
  def done_problem(step)
    copy = DealActivity.find(step.id)
    copy.status = "Complete"
    "#{step.title} can't be marked as done: #{copy.errors.full_messages.to_sentence}. Do it on the deal's page." unless copy.valid?
  end

  # Emailing an investor always needs the passkey; most steps email nobody, so it is asked for only then
  def investor_email(step)
    deal.enable_notifications && step.notify_investor ? { "emails" => true, "risk" => "emails the investor" } : {}
  end

  def emailed(step)
    return [] unless deal.enable_notifications

    [("Your firm's admins are emailed." if step.notify_employees), ("The investor's contacts are emailed that they moved to #{step.title}." if step.notify_investor)].compact
  end
end
