# frozen_string_literal: true

require "digest"

# One thing Jarvis may ask for. A subclass answers the design's questions (jarvis_actions_design.md §7):
#
#   FIELDS       what values do I take? Anything else is refused
#   problem      may this person do it, and is it possible now? (the page's own policy and the model's own validations)
#   preview      what will happen? Written here, never by the model
#   apply        do it, by the same save the page's button makes
#   fingerprint  the figures that must not move between the card and the change
#
# Some work goes on in the background after the save (a call's remittances, notices, emails). Such an action says what is
# still missing (waiting_for), and the plan waits for it before the next step.
#
# A step can be about something an earlier step makes: its value is then "step:1" instead of an id (D3). Until that step has run, the action gets
# the unsaved record that step will save, so it can be checked and shown on the card.
#
# `risk` is fixed per class: approving, marking paid and emailing investors have one, and the whole plan then needs a passkey.
class JarvisAction
  # Said to the person as it is
  class Failed < StandardError; end

  # type: text, line (one line of text), date, number, person (a colleague), list (one of the words in `in`), id (a record's id, or "step 1")
  Field = Struct.new(:name, :type, :label, :about, :required, :in, keyword_init: true)

  # An earlier step of the same plan. record: what it made, nil until it has run, and nil again if that was deleted since
  Earlier = Struct.new(:action, :record, :saved, keyword_init: true) do
    # The unsaved one only before the step has run: saving something about it later would create a deleted record again
    def made = saved ? record : action.draft_record
  end
  STEP = /\Astep[ :]?([1-9]\d?)\z/i

  # Where a value came from, on the card
  HEARD = "as Jarvis heard it"
  LOOKED_UP = "looked up"

  attr_reader :user, :inputs, :earlier

  class << self
    # @return [String] the name Jarvis calls it by
    def key = self::KEY
    def label = self::LABEL
    def about = self::ABOUT
    def fields = self::FIELDS

    # Why this kind of step needs a passkey, as "step 2 ...": "emails investors", "approves the call". nil: a click is enough, unless the
    # preview gives a "risk" of its own
    def risk = nil
    def risky? = risk.present?
    def emails_investors? = false

    # Is Jarvis told of it in this person's firm? The switch of its area; what they may do is its policy's to say
    def offered_to?(_user) = true

    # The record whose page shows what was saved: a draw or a charge has none of its own
    def page_of(record, _inputs) = record

    # The class name of the record it makes, for later steps to refer to. nil: it makes none
    def creates = nil

    # May it run again after its background work stopped partway, doing only what is missing (D16)? Never for one that creates a record
    def resumes? = false

    # @return [Integer, nil] 1 for "step 1" or "step:1"
    def step_number(value) = value.to_s.strip[STEP, 1]&.to_i

    def field(name) = fields.find { |field| field.name == name.to_s }

    # Only text, dates, numbers, colleagues and lists can be corrected on the card; which record a step is about cannot
    def editable_fields = fields.select { |field| %w[text line date number person list].include?(field.type) && field.name != "record_type" }

    # Turns what the model (or the card's form) sent into stored values. Names become ids here.
    # @return [Array(Hash, nil), Array(nil, String)] the values, or what is wrong in words
    def read(user, raw)
      JarvisActionInputs.new(self, user, raw).read
    end
  end

  # @param inputs [Hash{String => String}] values already read by .read
  # @param earlier [Hash{Integer => Earlier}] the steps before this one, by number
  def initialize(user, inputs, earlier: {})
    @user = user
    @inputs = inputs.to_h.stringify_keys
    @earlier = earlier
  end

  # @return [String, nil]
  def problem = raise(NotImplementedError)

  # @return [Hash] title, desc, icon, tone, sources; and when they apply: changes, notes (sentences), split ([[name, amount], ...]), expect
  #   (figures `difference` compares the result with)
  def preview = raise(NotImplementedError)

  # @return [ApplicationRecord] what was created or changed
  # @raise [Failed]
  def apply = raise(NotImplementedError)

  # Did it finish as the person was shown? Asked after the save. For a save that is all or nothing there is nothing to compare
  # @param shown [Hash] the preview the person approved
  # @return [String, nil] what is different, in words; the plan then stops (E2)
  def difference(_record, _shown = {}) = nil

  # For an action whose work goes on in the background, once saved
  # @return [String, nil] what is still missing ("1 of 2 notices made."); nil when it has finished
  def waiting_for(_record, _shown = {}) = nil

  # For an action that creates: the unsaved record later steps are checked against
  def draft_record = nil

  # What must still be true when the change is made. The id alone is not enough: a changed value must differ. For something an earlier step
  # makes there is nothing yet to hold still: that step compares its own result with the card
  def figures = {}

  def fingerprint = Digest::SHA256.hexdigest(JarvisPlan.canonical({ "key" => self.class.key, "inputs" => inputs, "figures" => figures }))

  # The record two steps of one plan must not both be about in the same way, or nil
  def subject = nil

  private

  # The record a value names: one in the user's own scope, or what an earlier step makes
  def find_record(name, model)
    number = self.class.step_number(inputs[name])
    return Pundit.policy_scope!(user, model).find_by(id: inputs[name]) unless number

    step = earlier[number]
    return unless step && step.action.class.creates == model.name

    step.saved ? Pundit.policy_scope!(user, model).find_by(id: step.record&.id) : step.made
  end

  def from_step?(name) = self.class.step_number(inputs[name]).present?

  # Not made yet: its step is still to run
  def promised?(name) = from_step?(name) && !earlier[self.class.step_number(inputs[name])]&.saved

  # Another step before this one, of one of these kinds, about the same record
  def earlier_step?(name, *keys) = earlier.values.any? { |step| keys.include?(step.action.class.key) && step.action.inputs[name] == inputs[name] }

  # The first step before this one, of one of these kinds, that the block picks: what this step's card shows would be out of date once it has run
  # @return [Integer, nil] its number
  def earlier_change(*keys) = earlier.find { |_number, step| keys.include?(step.action.class.key) && yield(step.action) }&.first

  def policy_allows?(record, query) = Pundit.policy!(user, record).public_send(query)

  # Tries something that only a save can tell, and takes it back, with any job it queued
  def trial
    result = nil
    DeferJobsToCommit.during do
      ApplicationRecord.transaction(requires_new: true) do
        result = yield
        raise ActiveRecord::Rollback
      end
    end
    result
  end

  # The page's own save, or the model's own words for why not
  def save!(record)
    raise Failed, "#{record.errors.full_messages.to_sentence}." unless record.save

    record
  end

  def errors_of(record) = record.valid? ? nil : "#{record.errors.full_messages.to_sentence}."

  def person(id) = id.present? ? EntityStaff.for(user.entity).users.find_by(id:) : nil

  def about_record
    return if inputs["record_id"].blank?

    @about_record ||= if from_step?("record_id")
                        step = earlier[self.class.step_number(inputs["record_id"])]
                        step.made if step && step.action.class.creates == inputs["record_type"]
                      else
                        QuickCaptureOwner.resolve(user, inputs["record_type"], inputs["record_id"])
                      end
  end

  def about_problem
    "The #{inputs['record_type'].to_s.titleize.downcase} it is about was not found, or you can't open it." if inputs["record_id"].present? && about_record.nil?
  end

  def day(value) = I18n.l(value.is_a?(Date) ? value : Date.iso8601(value))

  def money(cents, currency) = ApplicationController.helpers.money_to_currency(Money.new(cents.to_d.round, currency), {})

  def count_of(number, noun) = "#{number} #{noun.pluralize(number)}"

  # At most `limit` names, then "and N more"
  def names(list, limit = 5) = list.size > limit ? "#{list.first(limit).join(', ')} and #{list.size - limit} more" : list.to_sentence

  # Plain words into the rich-text field: anything that looks like markup is shown, not obeyed
  def html(text) = ActionController::Base.helpers.simple_format(ERB::Util.html_escape(text))

  # Where each value came from. "As Jarvis heard it" asks the person to check it: the server can't prove what was said
  def source(label, from) = { "label" => label, "from" => from }
end
