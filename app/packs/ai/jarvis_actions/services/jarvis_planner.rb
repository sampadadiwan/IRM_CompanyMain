# frozen_string_literal: true

# Writes and changes DRAFT plans. It never changes a record: the only thing it saves is the plan.
#
#   suggest   Jarvis's steps for one request; the person's earlier draft is replaced (one open plan each)
#   revise    steps changed, removed or added, by Jarvis when asked or by the person on the card. Always a new version (H3, H4)
#   refresh   the same steps with today's figures, when something moved before the approval (E1)
#   finish    a new draft of what a stopped plan did not do (H5)
#
# Every step is read, checked and previewed here by its own action, so what the card says never comes from the model.
class JarvisPlanner
  # What else changed with it (`note`) is said on the card
  Result = Struct.new(:plan, :refusal, :note, keyword_init: true) do
    def ok? = refusal.nil?
  end
  # One step on its way into a plan. mark: "changed" (by Jarvis) or "edited" (by the person on the card).
  # asked: someone just asked for this step, so one that can't be done is refused in words. Otherwise it is kept and shown with its problem, and
  # the plan can't be approved until it is changed or removed
  Draft = Struct.new(:key, :inputs, :mark, :asked, keyword_init: true)

  class Refused < StandardError
  end

  NOTHING_LEFT = "This plan has nothing left to finish."

  def initialize(user, session: nil, turn_seq: nil)
    @user = user
    @session = session
    @turn_seq = turn_seq
  end

  # @param steps [Array<Hash>] [{ "action" => "create_task", "values" => {...} }]
  def suggest(steps)
    answer do
      create(read_all(steps))
    end
  end

  # @param changes [Hash{Integer => Hash}] step number => the values that change
  # @param remove [Array<Integer>] step numbers
  # @param add [Array<Hash>] as in suggest, put at the end
  # @param mark [String] who changed it
  # @param version [Integer, nil] the card the person was looking at: step 2 of an older one could be another step by now
  def revise(plan, changes: {}, remove: [], add: [], mark: "changed", version: nil)
    answer do
      changing(plan) do
        raise Refused, JarvisPlanApprove::OLD_VERSION if version && plan.version != version

        unknown = (changes.keys + remove) - plan.steps.map(&:position)
        raise Refused, "There is no step #{unknown.first}. The plan has #{plan.steps.size}." if unknown.any?

        drafts = without(remove, numbered(plan.steps.to_a, changes, remove, add, mark))
        raise Refused, "That would leave no steps. Dismiss the plan instead." if drafts.empty?

        # A step left as it was may have gone stale: it is shown with its problem, never a reason to lose the change just made
        rewrite(plan, drafts)
      end
    end
  end

  def refresh(plan)
    answer { changing(plan) { rewrite(plan, plan.steps.map { |step| as_it_was(step) }) } }
  end

  def finish(plan)
    answer do
      drafts = plan.with_lock do
        # Locked before anything else is read: this waits for a step still being saved, and an earlier plain read would go on showing it as
        # not done (MySQL reads from the first one's snapshot), so it would be done again
        steps = plan.steps.lock.to_a
        raise Refused, NOTHING_LEFT unless plan.resumable? && steps.any? { |step| !step.done? }

        unchecked = steps.select(&:waiting?)
        left = steps.reject { |step| step.done? || settled?(step) }
        # No new card will be made for the person to check, so the result is compared with the old one, as the runner would have
        wrong = unchecked.filter_map { |step| wrong_with(step) }.first if left.empty?
        # A run that lost its job is closed off first, so it can never wake up beside the new plan
        outcome = left.any? ? "It was interrupted." : wrong
        plan.update!(status: outcome ? "stopped" : "done", outcome:, finished_at: Time.current) if plan.running?
        next [] if left.empty?

        # What a finished step made is a record now, and is named by its id
        numbers = steps.select(&:saved?).to_h { |step| [step.position, step.record_id.to_s] }
        left.each_with_index { |step, index| numbers[step.position] = "step:#{index + 1}" }
        left.map { |step| renumber(as_it_was(step), numbers) }
      end
      # Only the end of the last step was left to notice: the plan is done, and nothing needs approving
      drafts.empty? ? plan.reload : create(drafts, continues: plan)
    end
  end

  private

  # For "Finish the rest" of a plan whose job was lost after a step was saved. The new card is worked out from today's records and approved
  # afresh, so its result need not match the old card, but its background work must have finished
  # @return [Boolean] false: there is something left of it to do
  def settled?(step)
    return false unless step.waiting?

    missing = step.record && step.action_class && step.action(@user).waiting_for(step.record, step.shown)
    return false if missing && step.action_class.resumes?
    raise Refused, "Step #{step.position} is saved, but its work has not finished: #{missing} Try again in a while, or dismiss this plan." if missing

    step.update!(status: "done", message: nil, finished_at: Time.current)
  end

  # @return [String, nil]
  def wrong_with(step)
    return "Step #{step.position} is done, but what it made or changed is no longer there." if step.record.nil? && step.record_id

    difference = step.record && step.action_class && step.action(@user).difference(step.record, step.shown)
    "Step #{step.position} is done, but not as shown: #{difference}".truncate(500) if difference
  end

  def answer
    @note = nil
    plan = yield
    Result.new(plan:, note: @note)
  rescue Refused => e
    Result.new(refusal: e.message)
  end

  def read(key, values, number)
    raise Refused, "Step #{number}: there is no action #{key.to_s.truncate(40)}. Use one of: #{JarvisActionCatalogue.offered(@user).join(', ')}." unless JarvisActionCatalogue.key?(key)

    inputs, problem = JarvisActionCatalogue.fetch(key).read(@user, values)
    raise Refused, "Step #{number}: #{problem}" if problem

    Draft.new(key: key.to_s, inputs:, asked: true)
  end

  # Every step is read before any is refused, so what is missing from all of them is asked for in one question
  def read_all(steps, after: 0)
    problems = []
    drafts = steps.each_with_index.map do |step, index|
      read(step["action"], step["values"], after + index + 1)
    rescue Refused => e
      problems << e.message
      nil
    end
    raise Refused, problems.join(" ") if problems.any?

    drafts
  end

  def revised(step, values, mark)
    return as_it_was(step) if values.nil?

    # Only the values sent are read again; which record the step is about, and the rest, stay as they were
    draft = read(step.action_key, step.inputs.to_h.merge(values.to_h.stringify_keys), step.position)
    draft.mark = mark
    draft
  end

  # Every step under the number the card shows, the changes made, and the added ones after them
  # @return [Hash{Integer => Draft}]
  def numbered(steps, changes, remove, add, mark)
    drafts = steps.to_h { |step| [step.position, revised(step, (changes[step.position] unless remove.include?(step.position)), mark)] }
    read_all(add, after: steps.size).each_with_index { |draft, index| drafts[steps.size + index + 1] = draft }
    drafts
  end

  # Takes out the removed steps and every step that needs one of them (H4). The rest move up, and "step:3" goes on meaning the same step
  # @return [Array<Draft>]
  def without(remove, drafts)
    gone = remove.uniq
    drafts.each do |number, draft|
      needed = (steps_named(draft) & gone).first
      next if needed.nil? || gone.include?(number)
      # Just asked for with a step that is going: a contradiction, not something to drop quietly
      raise Refused, "Step #{number} needs step #{needed}, which would be removed." if draft.asked

      gone << number
    end
    @note = went_too(gone - remove)
    numbers = (drafts.keys - gone).each_with_index.to_h { |number, index| [number, "step:#{index + 1}"] }
    drafts.except(*gone).values.map { |draft| renumber(draft, numbers) }
  end

  def steps_named(draft) = draft.inputs.to_h.slice(*id_names(draft.key)).values.filter_map { |value| JarvisAction.step_number(value) }

  def went_too(numbers)
    return if numbers.empty?

    "#{'Step'.pluralize(numbers.size)} #{numbers.to_sentence} went too: #{numbers.one? ? 'it needed' : 'they needed'} a step you removed."
  end

  # Only an id can name a step: a note may well say "step 1"
  def id_names(key)
    JarvisActionCatalogue.key?(key) ? JarvisActionCatalogue.fetch(key).fields.select { |field| field.type == "id" }.map(&:name) : []
  end

  def renumber(draft, numbers)
    ids = id_names(draft.key)
    draft.inputs = draft.inputs.to_h do |name, value|
      number = JarvisAction.step_number(value) if ids.include?(name)
      [name, number ? numbers.fetch(number, value) : value]
    end
    draft
  end

  def as_it_was(step) = Draft.new(key: step.action_key, inputs: step.inputs.to_h, mark: step.shown["mark"])

  # Only the person's own open draft can change
  def changing(plan)
    plan.with_lock do
      raise Refused, "That plan has been approved or closed. Ask for a new one." unless plan.draft?
      raise Refused, "That plan is from an earlier day. Ask for a new one." if plan.lapsed?

      yield
      plan
    end
  end

  def create(drafts, continues: nil)
    rows = rows_for(drafts)
    JarvisPlan.transaction do
      # The person's row is the lock, so two requests at once can't leave two open plans
      User.lock.find(@user.id)
      # One statement, so a plan approved a moment ago is no longer a draft and is left running
      JarvisPlan.where(user_id: @user.id, status: "draft").update_all(status: "superseded", updated_at: Time.current)
      plan = JarvisPlan.new(entity_id: @user.entity_id, user: @user, jarvis_session_id: @session&.id, turn_seq: @turn_seq, continues_plan: continues,
                            expires_at: Time.zone.now.end_of_day)
      write(plan, rows)
    end
  end

  def rewrite(plan, drafts)
    rows = rows_for(drafts)
    plan.version += 1
    # An answer signed for the last version is no use for this one
    plan.assign_attributes(nonce: nil, challenge: nil, challenge_expires_at: nil)
    plan.steps.destroy_all
    write(plan, rows)
  end

  def write(plan, rows)
    steps = rows.map { |row| JarvisPlanStep.new(row) }
    plan.title = plan_title(rows)
    plan.digest = JarvisPlan.digest_of(steps)
    plan.save!
    steps.each { |step| step.update!(jarvis_plan: plan) }
    plan.steps.reset
    plan
  end

  def rows_for(drafts)
    raise Refused, "A plan needs at least one step." if drafts.empty?
    raise Refused, "A plan can have #{JarvisPlan::MAX_STEPS} steps at most. Split it into two requests." if drafts.size > JarvisPlan::MAX_STEPS

    seen = {}
    earlier = {}
    drafts.each_with_index.map do |draft, index|
      number = index + 1
      action = JarvisActionCatalogue.fetch(draft.key).new(@user, draft.inputs, earlier: earlier.dup) if JarvisActionCatalogue.key?(draft.key)
      problem = action ? action.problem : JarvisPlanStep::SWITCHED_OFF
      raise Refused, "Step #{number}: #{problem}" if problem && draft.asked

      # The same thing twice on one record is a mishearing, not a plan
      twin = action&.subject && [draft.key, action.subject]
      raise Refused, "Steps #{seen[twin]} and #{number} do the same thing to the same record. Put them in one step." if twin && seen[twin]

      seen[twin] = number if twin
      earlier[number] = JarvisAction::Earlier.new(action:) if action
      { position: number, action_key: draft.key, inputs: draft.inputs, preview: preview_of(action, draft, problem),
        fingerprint: problem ? "" : action.fingerprint }
    end
  end

  def preview_of(action, draft, problem)
    shown = if problem
              { "icon" => "alert-triangle", "tone" => "red", "title" => action&.class&.label || draft.key.humanize, "problem" => problem }
            else
              action.preview
            end
    # What the person typed on the card is no longer "as Jarvis heard it"
    shown = shown.merge("sources" => [{ "label" => "Values", "from" => "changed by you" }]) if draft.mark == "edited" && !problem
    shown.merge("mark" => draft.mark).compact
  end

  def plan_title(rows)
    first = rows.first[:preview]["title"].to_s
    rest = rows.size - 1
    (rest.zero? ? first : "#{first.truncate(90)}, and #{rest} more #{'step'.pluralize(rest)}").truncate(120)
  end
end
