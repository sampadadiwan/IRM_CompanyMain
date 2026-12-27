# ① Every change to a loan described in words, in one place. Each runs under the draft's row lock and starts by checking
# that the person's page showed the latest terms (E41), so two people never overwrite each other. A change is one round;
# it keeps what was there before, so undo is exact. Who may act is LoanTermsDraftPolicy's job.
# Worked examples H43–H46, E39–E42, X32 — openspec/changes/debt-fund-management/business-rules.md#4-describing-a-loan-in-words--phase-3
module LoanTermsDraftAction
  Result = Struct.new(:draft, :error, keyword_init: true) do
    def ok? = error.nil?
  end

  STALE = "These terms changed since you opened them. Check them, then try again".freeze
  BUSY = "CapHive is still working on the last request".freeze

  module_function

  # H41, H42: the text or the file is saved first, then read in the background
  def start(loan, user:, description:, file: nil)
    problem = file_problem(file) || ("Write what was agreed, or choose a term sheet" if description.blank? && file.blank?) || LoanAiLimit.refusal(user)
    return Result.new(error: problem) if problem

    draft = nil
    round = nil
    error = nil
    LoanTermsDraft.transaction do
      # Two clicks make one draft
      loan.lock!
      next error = BUSY if loan.loan_terms_drafts.last&.running_round

      document = save_file(loan, user, file) if file.present?
      draft = loan.loan_terms_drafts.build(entity_id: loan.entity_id, user:, source_document: document, description: description.presence || document.name)
      unless draft.save
        error = draft.errors.messages.values.flatten.map { |m| "The description #{m}" }.to_sentence
        # The file isn't kept without its draft
        raise ActiveRecord::Rollback
      end

      round = draft.rounds.create!(entity_id: draft.entity_id, round_no: 1, kind: "draft", status: "running", user:)
    end
    return Result.new(error:) if error

    run(round, user)
    Result.new(draft:)
  rescue ActiveRecord::RecordInvalid => e
    # The file itself was refused, e.g. by its type
    Result.new(error: e.record.errors.full_messages.to_sentence)
  end

  # A correction in words, an answer in words, or a known figure: one AI round
  def ask(draft, kind:, user:, round_no:, input: nil, question_id: nil, figure: nil)
    round = nil
    result = change(draft, round_no) do
      # X32: before anything is queued
      next LoanAiLimit.refusal(user) if LoanAiLimit.refusal(user)
      next "Say what to change" if figure.nil? && input.blank?

      round = new_round(draft, kind, user, status: "running", input:, changes_offered: { "question_id" => question_id, "figure" => figure }.compact)
      next round.errors.map(&:message).map { |m| "Your text #{m}" }.to_sentence unless round.save

      nil
    end
    run(round, user) if result.ok?
    result
  end

  # H44: a figure the terms already give needs no AI. Either way it is checked again after every later change
  def figure(draft, which:, amount:, user:, round_no:)
    cents = LoanTerms.cents(amount)
    return Result.new(draft:, error: "Choose a payment and type its amount") unless LoanTermsFigures::WHICH.key?(which) && cents.positive?

    figures = LoanTermsFigures.new(draft.entity_id, draft.terms)
    return Result.new(draft:, error: "Answer the open questions first, so the payments can be worked out") if figures.payments.empty?

    figure = { "which" => which, "cents" => cents }
    return ask(draft, kind: "figure", user:, round_no:, figure:) unless figures.match?(which, cents)

    change(draft, round_no) { apply(draft, new_round(draft, "figure", user, changes_offered: { "figure" => figure }), []) }
  end

  # The figure was wrong, or no longer matters
  def forget_figure(draft, which:, user:, round_no:)
    change(draft, round_no) do
      figure = draft.known_figures.find { |f| f["which"] == which } or next "That figure was already removed"
      apply(draft, new_round(draft, "edit", user), []) { draft.known_figures -= [figure] }
    end
  end

  # H43: an answer picked or typed
  def answer(draft, question_id:, value:, user:, round_no:)
    question = draft.questions.find { |q| q["id"] == question_id }
    path = question && question["path"]
    # A list can't be picked, so its answer is read by the AI
    return ask(draft, kind: "answer", user:, round_no:, input: value, question_id:) if path && !LoanTermPaths.scalar?(path)

    change(draft, round_no) do
      next "That question was already answered" unless question && question["status"] == "open" && question["kind"] == "question"

      after = LoanTermPaths.clean(path, value) or next "Give an answer for #{LoanTermPaths.label(path).downcase_first}"
      apply(draft, new_round(draft, "answer", user), [{ "path" => path, "before" => nil, "after" => after }], by: "answer")
    end
  end

  # An assumption, or the sentences nobody could explain
  def confirm(draft, question_id:, user:, round_no:)
    change(draft, round_no) do
      item = draft.questions.find { |q| q["id"] == question_id && q["kind"] != "question" && q["status"] == "open" } or next "That was already confirmed"
      apply(draft, new_round(draft, "confirm", user, input: item["text"]), []) do
        draft.questions = draft.questions.map { |q| q["id"] == question_id ? q.merge("status" => "done") : q }
      end
    end
  end

  # E39: a term typed by a person is theirs, and only changes when they agree
  def edit(draft, path:, value:, user:, round_no:)
    return Result.new(draft:, error: "That term can’t be typed here") unless LoanTermPaths.known?(path) && LoanTermPaths.scalar?(path)

    change(draft, round_no) do
      after = LoanTermPaths.clean(path, value)
      next "#{LoanTermPaths.label(path)}: that isn’t a value it can have" if after.nil? && value.present?

      before = LoanTermPaths.get(draft.terms, path)
      next "#{LoanTermPaths.label(path)} is already that" if after == before

      apply(draft, new_round(draft, "edit", user), [{ "path" => path, "before" => before, "after" => after }], by: "you") { draft.locked_paths |= [path] }
    end
  end

  # H44, H45: one of the options offered. keep_locked leaves out the terms the person typed (E39)
  def accept(draft, round_id:, option:, keep_locked:, user:, round_no:)
    change(draft, round_no) do
      round = draft.rounds.find { |r| r.id == round_id.to_i && r.status == "proposed" }
      changes = round&.options&.dig(option.to_i, "changes") if option.to_i >= 0
      next STALE if changes.nil?

      changes = changes.reject { |c| draft.locked_paths.include?(c["path"]) } if keep_locked
      next "Every change here is to a term you typed" if changes.empty?

      round.user = user
      apply(draft, round, changes, by: "change") { draft.locked_paths -= changes.pluck("path") }
    end
  end

  def decline(draft, round_id:, round_no:)
    change(draft, round_no) do
      round = draft.rounds.find { |r| r.id == round_id.to_i && r.status == "proposed" } or next STALE
      round.update!(status: "declined")
      nil
    end
  end

  # H46: everything goes back to what it was before the last change; the round stays in the history
  def undo(draft, round_no:)
    change(draft, round_no) do
      round = draft.undoable_round or next "There is nothing to undo"
      draft.assign_attributes(round.terms_before.slice(*LoanTermsDraft::SNAPSHOT))
      round.update!(status: "undone")
      decline_proposals(draft)
      draft.update!(current_round_no: newest(draft), status: "ready")
      nil
    end
  end

  # Fills in the first terms of the loan, exactly as typing them would. Sending them for approval stays a separate step
  def use(draft, user:, round_no:)
    change(draft, round_no) do
      blockers = LoanTermsReadiness.new(draft).blockers
      next "Before you can use these terms: #{blockers.to_sentence}" if blockers.any?

      version = draft.loan.latest_version
      result = LoanTermsAction.save(version, { terms: draft.terms, schedule_source: "built", loan_terms_draft: draft, source_document_id: draft.source_document_id }, user:)
      next result.error unless result.ok?

      LoanTermsAction.keep_commitment(version, draft.loan)
      draft.update!(status: "used")
      nil
    end
  end

  # The terms with some changes made; nothing is saved
  def with_changes(terms, changes) = changes.reduce(terms) { |sofar, c| LoanTermPaths.set(sofar, c["path"], c["after"]) }

  # Runs the block under the row lock; it returns nil, or why nothing was changed
  def change(draft, round_no)
    error = nil
    draft.with_lock do
      draft.rounds.reset
      # E41, and a request that arrives while the AI is working
      error = BUSY if draft.running_round
      error ||= STALE if round_no.to_i != draft.current_round_no
      error ||= yield
    end
    Result.new(draft:, error:)
  end

  def new_round(draft, kind, user, **attrs)
    draft.rounds.build(entity_id: draft.entity_id, round_no: (draft.rounds.filter_map(&:round_no).max || 0) + 1, kind:, user:, **attrs)
  end

  # Always called under the lock. The block makes the changes that aren't to a term
  def apply(draft, round, changes, by: nil)
    round.terms_before = draft.snapshot
    paths = changes.pluck("path")
    draft.terms = with_changes(draft.terms, changes)
    draft.sources = draft.sources.to_h.merge("terms" => sources_after(draft, changes, by))
    # What was asked or assumed about these terms is settled
    draft.questions = draft.questions.map { |q| paths.include?(q["path"]) && q["status"] == "open" ? q.merge("status" => "done") : q }
    settle_question(draft, round)
    draft.known_figures = draft.known_figures.reject { |f| f["which"] == round.figure["which"] } + [round.figure] if round.figure
    yield if block_given?
    ask_again(draft)
    round.changes_offered = round.changes_offered.to_h.merge("applied" => changes)
    round.status = "applied"
    round.save!
    decline_proposals(draft)
    # A used draft that changes again has to be used again
    draft.update!(current_round_no: round.round_no, status: "ready")
    nil
  end

  # A question answered in words, whatever terms the answer changed
  def settle_question(draft, round)
    return if round.question_id.nil?

    draft.questions = draft.questions.map { |q| q["id"] == round.question_id ? q.merge("status" => "done") : q }
  end

  # Code's own questions follow the terms: a floating rate needs a benchmark, a fixed one doesn't
  def ask_again(draft)
    kept = draft.questions.reject { |q| q["id"].to_s.start_with?("need-") && q["status"] == "open" }
    draft.questions = kept + LoanTermsDrafter.missing_questions(draft.terms, kept)
  end

  def sources_after(draft, changes, by)
    changes.each_with_object(draft.term_sources.deep_dup) do |change, from|
      next from.delete(change["path"]) if change["after"].nil?

      from[change["path"]] = from[change["path"]].to_h.merge("by" => by)
    end
  end

  def decline_proposals(draft) = draft.rounds.each { |r| r.update!(status: "declined") if r.status == "proposed" }

  def newest(draft) = draft.rounds.select { |r| r.status == "applied" }.map(&:round_no).max || 0

  # Outside every transaction, so the job finds the round
  def run(round, user)
    LoanAiLimit.count!(user)
    LoanTermsDraftJob.perform_later(round.id)
  end

  def file_problem(file)
    return if file.blank?
    return "Choose a PDF or a Word (.docx) file" unless file.respond_to?(:original_filename) && LoanTermSheetText::EXTENSIONS.include?(File.extname(file.original_filename.to_s).downcase)

    "Choose a file smaller than #{LoanTermSheetText::MAX_FILE / 1.megabyte} MB" if file.size > LoanTermSheetText::MAX_FILE
  end

  # H42: kept with the loan's other documents
  def save_file(loan, user, file)
    Document.create!(owner: loan, entity_id: loan.entity_id, user:, name: File.basename(file.original_filename.to_s, ".*").squish.first(100).presence || "Term sheet",
                     file:, orignal: true, send_email: false)
  end
end
