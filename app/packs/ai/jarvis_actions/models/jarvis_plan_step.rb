# frozen_string_literal: true

# One step of a JarvisPlan: an action from the catalogue, its values, what the person was shown, and what came of it.
class JarvisPlanStep < ApplicationRecord
  STATUSES = %w[pending running waiting done failed].freeze

  belongs_to :jarvis_plan, inverse_of: :steps
  # What it made or changed. Written only by JarvisPlanRunner; nil when it was deleted since
  belongs_to :record, polymorphic: true, optional: true

  validates :position, numericality: { only_integer: true, in: 1..JarvisPlan::MAX_STEPS }
  validates :action_key, inclusion: { in: ->(_) { JarvisActionCatalogue.keys } }, on: :create
  validates :status, inclusion: { in: STATUSES }

  STATUSES.each { |name| define_method(:"#{name}?") { status == name } }

  # Still to be done. One left "running" by a restart saved nothing (the change and "done" are saved together), so it is done again
  def open? = pending? || running?

  # Its change is saved, so it is never simply done again. waiting: its background work or its check has not finished
  def saved? = done? || waiting?

  SWITCHED_OFF = "CapHive has switched this action off."
  CHANGED = "Something it depends on changed after you were shown it."

  # nil once the action is out of the catalogue: old plans can still be read
  def action_class = JarvisActionCatalogue.key?(action_key) ? JarvisActionCatalogue.fetch(action_key) : nil

  # An action nobody knows any more is treated as the risky kind. Some are risky only for some records: moving a deal on emails the investor
  # only where the deal's step says so. The server wrote that with the card, and its figures hold it still until the step runs
  def risky? = risk.present?
  def risk = action_class.nil? ? "is switched off" : action_class.risk || shown["risk"].presence

  # What "Open" on a finished step leads to, or nil
  def page = record && action_class&.page_of(record, inputs.to_h)

  # @param user [User] who it will be done as
  # @return [JarvisAction] built fresh, so it reads today's records
  def action(user) = action_class.new(user, inputs.to_h, earlier: earlier(user))

  # The steps before this one, for a value like "step:1" (D3)
  # @return [Hash{Integer => JarvisAction::Earlier}]
  def earlier(user)
    before = jarvis_plan.steps.select { |step| step.position < position && step.action_class }.sort_by(&:position)
    before.each_with_object({}) do |step, done|
      done[step.position] = JarvisAction::Earlier.new(action: step.action_class.new(user, step.inputs.to_h, earlier: done.dup), record: (step.record if step.saved?), saved: step.saved?)
    end
  end

  # Asked when the plan is approved and again just before the step runs
  # @return [String, nil] why it can't be done now as shown
  def refusal_for(user)
    return SWITCHED_OFF unless action_class

    problem = action(user).problem
    return problem if problem

    # Built again, never the one above: trying the change may have waited for a colleague's to finish, and what was read before that is old.
    # The locks taken by the trial are kept, so nothing can change between this look and the save
    CHANGED unless ActiveSupport::SecurityUtils.secure_compare(action(user).fingerprint, fingerprint)
  end

  def shown = preview.to_h

  def title = shown["title"].to_s
end
