# frozen_string_literal: true

# The Support Assistant's only write: fixes a Word template's automatically fixable merge-field problems
# (openspec/changes/add-sablon-template-check, card ⑥/⑧, decisions D8–D10). Web chat only (E55).
#
# Two calls, so an overwrite is never a surprise:
#   preview — the fix is worked out on a scratch copy; nothing is saved. Returns the overwrite warning,
#             written here (never by the model) and shown by the app under the answer word for word, and
#             a signed reference.
#   apply   — needs that reference: signed (purpose :template_fix), 15 minutes, bound to this user, this
#             chat, this template and its current file, issued in the turn directly before (S-6), used once, and applied before any lookup result has come back in the turn.
#
# Apply, in one transaction (lld › Transactions): lock the template → the file is still the previewed one →
# the old file is kept as a "(before fix …)" copy that is not a template → the fixed file replaces the
# template's (audited "Fixed by … via the Support Assistant") → a template_checks row with the reference's
# nonce (unique: a second apply rolls back). The uploader's bell alert is sent after commit.
# Worked examples H9, H10, H13–H16, E35–E42, E49–E54, E61, X9, X13–X17, X19, X20.
class SupportAssistantFixTemplateTool < RubyLLM::Tool
  PURPOSE = :template_fix
  EXPIRES_IN = 15.minutes
  CONFIRM = "yes, overwrite"

  # Fixed replies (the model relays them; none depends on the model's wording)
  NOT_ALLOWED = "You can view this template but not change it, so it cannot be fixed from here. " \
                "Ask someone who can edit the template."
  NOT_WORD = "This is not a Word template; only Word templates can be fixed."
  WORDS_WOULD_CHANGE = "This template's problems cannot be fixed automatically without changing the document's " \
                       "words, so nothing was prepared. Fix them in Word."
  CLEAN = "This template has no problems to fix."
  EXPIRED = "This preview has expired or is not valid. Call fix_document_template with mode \"preview\" again and " \
            "show the new warning."
  OTHER_CHAT = "This preview was made in another chat or by another user. Call mode \"preview\" again and show the " \
               "new warning."
  SAME_TURN = "A fix is applied only after the user replies \"#{CONFIRM}\" to the warning, in their next message. " \
              "Show the warning and wait.".freeze
  # S-6 Rule A — the proposal is not the latest turn's; Rule B — an earlier model response in this turn already
  # got a lookup result back
  NOT_LATEST = "That proposal is no longer the latest. Ask me to check the template again."
  NOT_FIRST = "A fix is applied only when it is the first thing done after the user's \"#{CONFIRM}\", and " \
              "something was looked up before it in this turn. Nothing was changed. Tell the user: ask me to check " \
              "the template again, then reply \"#{CONFIRM}\" to the new warning.".freeze
  CHANGED = "The template's file was changed after the preview. Call mode \"preview\" again and show the new warning " \
            "for the file as it is now."
  USED = "This fix was already applied; nothing more was changed."
  FAILED = "The fix could not be applied; nothing was changed."

  description "Fix a Word template's merge-field problems that the Template Check marks auto_fixable (never its " \
              "words). Two steps: mode \"preview\" (nothing is saved; returns a reference, and the app shows the " \
              "overwrite warning to the user itself), then — only in a later turn, after the user replies " \
              "\"#{CONFIRM}\" — mode \"apply\" with that reference. Never call apply in the same turn as preview."

  parameter :document_id, type: :integer, description: "The template's document ID.", required: true
  parameter :mode, type: :string, description: "\"preview\" or \"apply\".", required: true
  parameter :reference, type: :string, description: "For apply: the reference the preview returned.", required: false

  # @param user [User] the GP asking
  # @param session [AgentChatSession, nil] this chat
  # @param request_id [String] this turn (a preview's reference cannot be applied in the turn that made it)
  # @param recorder [#call, nil] the read log (tool:, summary:, outcome:, reason:)
  # @param keep_terms [Set, nil] field names the answer check keeps (the fix names the fields it changed)
  # @param notices [Array, nil] app-written text shown under the answer word for word (the warning)
  # @param earlier_results [#call, nil] S-6 Rule B — called with the apply's tool call; true when an earlier model
  #   response in this turn got a (non-exempt) tool result back (nil: unchecked)
  def initialize(user:, session:, request_id:, recorder: nil, keep_terms: nil, notices: nil, earlier_results: nil)
    super()
    @user = user
    @session = session
    @request_id = request_id.to_s
    @recorder = recorder
    @keep_terms = keep_terms
    @notices = notices
    @earlier_results = earlier_results
  end

  def name
    "fix_document_template"
  end

  # @param tool_call [RubyLLM::ToolCall, nil] passed by ruby_llm; tells Rule B which model response this call is in
  def execute(document_id:, mode:, reference: nil, tool_call: nil)
    case mode.to_s
    when "preview" then preview(document_id)
    when "apply" then apply(document_id, reference, tool_call)
    else refuse(document_id, mode, "mode must be \"preview\" or \"apply\"", "invalid_arguments")
    end
  rescue StandardError => e
    # Never raise into the chat loop; the transaction has rolled back
    Rails.logger.error("[SupportAssistantFixTemplateTool] #{mode} #{document_id}: #{e.class}: #{e.message}")
    record(document_id, mode, "error", e.class.name.demodulize.truncate(60))
    { error: FAILED }
  end

  private

  # ── Preview (H13, E40, E51, E52, X9) ───────────────────────────────────────────────────────────────

  def preview(document_id)
    template, message = editable_template(document_id)
    return refuse(document_id, "preview", message, "not_allowed") unless template

    # The fixed copy is only read here, so its temp folder goes as soon as the fixer is done
    result = template.file.download { |file| SablonTemplateFixer.call(file.path) { |fixed| fixed } }
    keep_fields(result)
    # E52 — nothing to fix
    return done(document_id, "preview", message: CLEAN) if result.problems_before.zero?
    # X9 backstop — the fixer refused its own result because a word would change (checked before "nothing to
    # fix", since a refused result reports no changes)
    return done(document_id, "preview", message: WORDS_WOULD_CHANGE, remaining: problem_rows(result.remaining)) unless result.accepted?
    # E40, E51 — only problems a person must fix: no warning, no reference
    return done(document_id, "preview", message: nothing_fixable_message, remaining: problem_rows(result.remaining)) if result.changes.empty?

    # The before-fix copy's time: the same in the warning and, through the reference, at apply
    @copy_at = Time.zone.now

    warning = warning_text(template, result)
    # H13 — the app shows the warning itself, under the answer
    @notices&.push(warning)
    done(document_id, "preview", reference: sign(template), changes: result.changes,
                                 could_not_fix_safely: result.skipped, remaining: problem_rows(result.remaining),
                                 note: "The overwrite warning is shown to the user under your answer. Do not repeat " \
                                       "it; ask them to read it and reply \"#{CONFIRM}\".")
  end

  # ── Apply (H14, H15, E50, E53, E54, E61, X14, X16, X17, X19, X20) ──────────────────────────────────

  def apply(document_id, reference, tool_call = nil)
    payload = verify(reference)
    # X16 — expired or tampered
    return refuse(document_id, "apply", EXPIRED, "expired") unless payload

    # X14 — another user's or another chat's preview, or another template's
    same_place = payload["user_id"] == @user.id && payload["chat_session_id"] == @session&.id && payload["document_id"] == document_id.to_i
    return refuse(document_id, "apply", OTHER_CHAT, "other_chat") unless same_place
    # X19 — never in the turn that made the preview: the user has not replied yet
    return refuse(document_id, "apply", SAME_TURN, "same_turn") if payload["request_id"] == @request_id
    # S-6 Rule B — a tool result in an earlier model response of this turn (text a lookup returned) cannot stand in
    # for the user's reply. Calls in the same response as this one are fine.
    return refuse(document_id, "apply", NOT_FIRST, "not_first_call") if @earlier_results&.call(tool_call)
    # S-6 Rule A — only the proposal of the latest earlier turn can be applied: the turn after it
    return refuse(document_id, "apply", NOT_LATEST, "not_latest") unless latest_proposal?(payload)
    # X20 — already used (the unique index is the backstop)
    return refuse(document_id, "apply", USED, "already_applied") if TemplateCheck.exists?(fix_nonce: payload["nonce"])

    # X13 — update? again: rights may have changed since the preview
    template, message = editable_template(document_id)
    return refuse(document_id, "apply", message, "not_allowed") unless template

    outcome = apply_fix(template, payload)
    return refuse(document_id, "apply", outcome, outcome == CHANGED ? "file_changed" : "not_applied") if outcome.is_a?(String)

    copy, check, result = outcome
    # H15, E61 — after commit, the uploader's bell (not when they fixed it themselves)
    notify_uploader(template, copy)
    keep_fields(result)
    done(document_id, "apply", message: "Fixed and saved.", changes: result.changes, could_not_fix_safely: result.skipped,
                               remaining: check.problems.map { |p| p.slice("rule", "title", "field", "where", "fix") },
                               words: "#{result.words_before} before, #{result.words_after} after",
                               template_link: "/documents/#{template.id}", copy_name: copy.name,
                               copy_link: "/documents/#{copy.id}")
  rescue ActiveRecord::RecordNotUnique
    # X20 — two applies raced: the second one's nonce insert failed and rolled back
    refuse(document_id, "apply", USED, "already_applied")
  end

  # The transaction (lld › Transactions). Returns [copy, check, fix result] or a refusal text.
  def apply_fix(template, payload)
    stored = []
    ActiveRecord::Base.transaction do
      template.lock!
      # X17, E53 — the file must still be the one previewed
      return CHANGED unless template.file.id == payload["file_id"]

      # The fixed copy's temp folder lives until the transaction's writes are done, then goes
      template.file.download do |file|
        SablonTemplateFixer.call(file.path) { |result| save_fix(template, payload, result, stored) }
      end
    end
  rescue StandardError
    # Nothing was saved: remove the files uploaded for it, then report the failure
    stored.each { |file| file.delete if file.exists? }
    raise
  end

  # The writes of the fix (inside apply_fix's transaction). Returns [copy, check, fix result] or a refusal text.
  def save_fix(template, payload, result, stored)
    return WORDS_WOULD_CHANGE unless result.accepted?
    return "There is nothing to fix automatically any more." if result.changes.empty?

    # H14, H16 — the old file, kept as a copy that is never a template, named as the warning said
    @copy_at = Time.zone.parse(payload["copy_at"].to_s) || Time.zone.now
    copy = before_fix_copy(template)
    template.file.open { |io| copy.file_attacher.attach(io, storage: :store, metadata: file_metadata(template)) }
    stored << copy.file
    copy.save!

    # The fixed file, straight to permanent storage, so the stored check's file id is the final one
    metadata = file_metadata(template)
    File.open(result.fixed_path, "rb") { |io| template.file_attacher.attach(io, storage: :store, metadata:) }
    stored << template.file
    template.skip_template_check = true
    template.audit_comment = "Fixed by #{@user.full_name} via the Support Assistant"
    template.save!

    # The fixed file's check, with the reference's nonce (single use)
    fixed_result = SablonTemplateCheck.call_file(result.fixed_path)
    check = TemplateCheck.record!(template, fixed_result, source: "fix", user: @user, before_fix_document: copy,
                                                          fix_nonce: payload["nonce"])
    [copy, check, result]
  end

  # ── Helpers ───────────────────────────────────────────────────────────────────────────────────────

  # S-6 Rule A — the latest earlier answer is the proposal's turn. This turn's own placeholder (saved by the
  # controller before the job runs) and failed turns (hidden from the model's history; the user retries) don't count.
  def latest_proposal?(payload)
    answers = @session&.agent_chat_messages&.where(role: "assistant")&.order(:id)&.to_a
    latest = answers.rfind do |msg|
      meta = msg.metadata.to_h
      meta["request_id"].to_s != @request_id && meta["turn_status"] != "failed"
    end
    latest.present? && latest.metadata.to_h["request_id"].to_s == payload["request_id"].to_s
  end

  # X15 — visible (McpRecordLookup: scope + show?); X13 — editable (update?); a Word template
  def editable_template(document_id)
    template, message = McpRecordLookup.find(@user, "Document", document_id)
    return [nil, message] unless template
    return [nil, NOT_ALLOWED] unless Pundit.policy(@user, template).update?
    return [nil, NOT_WORD] unless template.template? && template.word_document?

    [template, nil]
  end

  # D10 — same entity, folder and owner; not a template, no owner tag, so no generation lists it
  def before_fix_copy(template)
    Document.new(entity_id: template.entity_id, folder: template.folder, owner: template.owner, user: @user,
                 name: copy_name(template), text: template.text, template: false, owner_tag: nil,
                 orignal: template.orignal, download: template.download, printing: template.printing,
                 # Keeping a copy is not news: no "document uploaded" email
                 send_email: false)
  end

  # The time is the preview's (kept in the reference), so the copy has the name the warning gave
  def copy_name(template)
    "#{template.name} (before fix #{I18n.l(@copy_at || Time.zone.now)})"
  end

  def file_metadata(template)
    { "filename" => template.file.original_filename, "mime_type" => template.file.mime_type }.compact
  end

  # D9 — the reference: who, which chat, which template and file, which turn, and a single-use nonce
  def sign(template)
    verifier.generate({ "document_id" => template.id, "user_id" => @user.id, "chat_session_id" => @session&.id,
                        "file_id" => template.file.id, "request_id" => @request_id, "nonce" => SecureRandom.uuid,
                        "copy_at" => (@copy_at || Time.zone.now).iso8601 },
                      purpose: PURPOSE, expires_in: EXPIRES_IN)
  end

  def verify(reference)
    return nil if reference.blank?

    verifier.verified(reference.to_s, purpose: PURPOSE)
  rescue ActiveSupport::MessageVerifier::InvalidSignature, ArgumentError
    nil
  end

  def verifier
    Rails.application.message_verifier(PURPOSE)
  end

  # H13 — the overwrite warning (proposal C6a), written here so it never depends on the model
  def warning_text(template, result)
    generated = Document.where(from_template_id: template.id)
    generated_count = generated.count
    # Out for signature or signed — not cancelled, voided, expired or failed ones (the statuses DocGenJob uses)
    esign_count = generated.where(esign_status: Document::ESIGN_ACTIVE_STATUSES + Document::ESIGN_COMPLETED_STATUSES).count
    # The folder as the Documents screen shows it: "Funds › Golden Angels Fund I › Documents"
    place = template.folder&.full_path.to_s.split("/").compact_blank.join(" › ")
    affects = ["Every document generated from this template from now on uses the fixed file."]
    if generated_count.positive?
      affects << "#{generated_count} #{'document'.pluralize(generated_count)} already generated from it " \
                 "#{generated_count == 1 ? 'is' : 'are'} NOT changed — regenerate them if they should change."
    end
    if esign_count.positive?
      affects << "#{esign_count} of those #{generated_count} #{esign_count == 1 ? 'is' : 'are'} out for e-signature or signed — " \
                 "#{esign_count == 1 ? 'it stays' : 'they stay'} as #{esign_count == 1 ? 'it is' : 'they are'}."
    end

    <<~TEXT.strip
      ## Overwrite warning
      ⚠ This will overwrite the live template "#{template.name}"#{" (#{place})" if place.present?}.

      **What will change:** #{result.changes.size} #{'change'.pluralize(result.changes.size)} fixing #{result.fixed_count} #{'problem'.pluralize(result.fixed_count)}:
      #{result.changes.map { |change| "- #{change}" }.join("\n")}

      No word of the document changes (#{result.words_before} words before and after).#{remaining_line(result)}

      **What it affects:**
      #{affects.map { |line| "- #{line}" }.join("\n")}

      **Your old file:** kept as "#{copy_name(template)}" in the same folder. Generation never uses it.

      Reply "#{CONFIRM}" to go ahead. Anything else leaves the template unchanged. This offer expires in 15 minutes.
    TEXT
  end

  # E50 — what the fix leaves for a person
  def remaining_line(result)
    return "" if result.remaining.empty?

    " #{result.remaining.size} #{'problem'.pluralize(result.remaining.size)} will remain for a person to fix in Word."
  end

  def nothing_fixable_message
    "None of this template's problems can be fixed automatically. Explain how to fix each in Word (see remaining)."
  end

  def problem_rows(problems)
    problems.map { |p| (p.respond_to?(:as_json) ? p.as_json : p).slice("rule", "title", "field", "where", "fix") }
  end

  # H11 — the field names this fix names may be shown in the answer
  def keep_fields(result)
    return unless @keep_terms

    names = result.changes.flat_map { |change| change.scan(/«([^»]+)»/).flatten } +
            problem_rows(result.remaining).flat_map { |row| row["field"].to_s.split }
    names.compact_blank.each { |name| @keep_terms.merge([name, name.delete_prefix("=")]) }
  end

  def notify_uploader(template, copy)
    uploader = template.user
    return if uploader.nil? || uploader.id == @user.id || !uploader.active? || uploader.entity_id != template.entity_id

    TemplateFixedNotifier.with(record: template, entity_id: template.entity_id, fixer_name: @user.full_name, copy_id: copy.id)
                         .deliver(uploader)
  end

  def done(document_id, mode, **result)
    record(document_id, mode, "ok", nil)
    result
  end

  def refuse(document_id, mode, message, reason)
    record(document_id, mode, reason == "not_allowed" ? "denied" : "error", reason)
    { error: message }
  end

  # Card ⑧ — every call in the read log, like the lookups (the tool name marks it a fix)
  def record(document_id, mode, outcome, reason)
    @recorder&.call(tool: name, summary: "document_id: #{document_id}, mode: #{mode}", outcome:, reason:)
  end
end
