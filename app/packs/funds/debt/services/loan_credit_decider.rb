# ⑤ Every step of a credit decision, in one place: suggested by CapHive, asked for, approved, rejected, dismissed, taken
# back, undone. What an approval does is LoanCreditEffects' job; who may act is LoanCreditDecisionPolicy's.
# Each step is one transaction. Lock order: the decision, then its loan, with no ordinary read in between, as MySQL would
# go on showing the loan as it was at that first read. The status is checked again under the lock, so of two people
# clicking at once the second reads who was first and nothing happens twice.
# Don't call this while holding the loan's lock: the order would be reversed, and two people could block each other.
# Worked examples H48, H49, H54–H57, E48, E49, X35, X36 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
class LoanCreditDecider
  Result = Struct.new(:decision, :errors, keyword_init: true) do
    def ok? = errors.empty?
    def error = errors.to_sentence
  end

  # What a person may fill in. The rest is worked out here or by the effect
  ATTRS = %i[effective_on until_on amount_cents recovery_pct reason loan_covenant_test_id choice details].freeze
  NOTE = 5..500

  class << self
    # CapHive's own suggestion. nil when this kind was already suggested for the same cause, or one is open already.
    # A withdrawn one may come back: nobody decided it, and its cause can return (a receipt that is reversed, E48)
    def suggest(loan, kind:, cause:, on:, reason:)
      kind = kind.to_s
      key = LoanCreditDecision.key_for(loan.id, kind)
      return if LoanCreditDecision.where(loan_id: loan.id, kind:, cause:).where.not(status: "withdrawn").exists? || LoanCreditDecision.exists?(open_key: key)

      # A savepoint, so that losing the race below doesn't spoil the caller's own transaction
      decision = LoanCreditDecision.transaction(requires_new: true) do
        row = LoanCreditDecision.create!(entity_id: loan.entity_id, loan_id: loan.id, kind:, cause:, effective_on: on, reason:, open_key: key)
        log(loan, "#{row.label} suggested", nil, reason)
        row
      end
      Result.new(decision:, errors: [])
    rescue ActiveRecord::RecordNotUnique
      # The morning job and a receipt can suggest the same thing at once
      nil
    end

    # Sends a decision for approval, or takes up a suggestion. Watch needs no approval, nor does going back from Watch
    # to Performing (S11): those take effect at once
    # @param attrs [Hash] ATTRS, already converted
    # @param decision [LoanCreditDecision, nil] the suggestion being taken up
    def request(loan, kind:, user:, attrs:, decision: nil)
      kind = kind.to_s
      attrs = attrs.to_h.symbolize_keys.slice(*ATTRS)
      key = LoanCreditDecision.key_for(loan.id, kind, attrs[:loan_covenant_test_id])
      # Asked for from the Actions menu while CapHive suggests the same: that suggestion is taken up
      decision ||= LoanCreditDecision.find_by(open_key: key, status: "suggested")

      result = in_transaction(decision || blank(loan, kind, attrs)) do
        row = decision && LoanCreditDecision.lock.find(decision.id)
        locked = Loan.lock.find(loan.id)
        row ||= LoanCreditDecision.new(entity_id: locked.entity_id, loan_id: locked.id, kind:)
        row.association(:loan).target = locked
        [row, send_off(row, locked, kind, attrs, key, user)]
      end
      announce(result, "requested", user) if result.ok? && result.decision.requested?
      result
    rescue ActiveRecord::RecordNotUnique
      Result.new(decision: blank(loan, kind, attrs), errors: ["#{LoanCreditDecision::LABELS[kind]} is already waiting for approval on this loan"])
    end

    # A restructure whose loan changed while it waited: the old request is closed and a new one sent, or neither (E-A)
    def resend(decision, user:, attrs:)
      result = nil
      LoanCreditDecision.transaction do
        result = withdraw(decision, user:, note: "Sent again with new figures")
        result = request(decision.loan, kind: decision.kind, user:, attrs:) if result.ok?
        raise ActiveRecord::Rollback unless result.ok?
      end
      result
    rescue ActiveRecord::Deadlocked, ActiveRecord::LockWaitTimeout
      Result.new(decision:, errors: ["Someone else is changing this loan. Try again"])
    end

    # The popup before it is sent: the same checks and figures, nothing saved
    def preview(loan, kind:, attrs:, decision: nil)
      row = decision || blank(loan, kind.to_s, {})
      row.assign_attributes(attrs.to_h.symbolize_keys.slice(*ATTRS))
      row.effective_on ||= Time.zone.today
      row.association(:loan).target = loan
      Result.new(decision: row, errors: [refusal(loan, row.kind)].compact.presence || LoanCreditEffects.for(row.kind).check(row))
    end

    def approve(decision, user:, note: nil)
      step(decision, from: %w[requested], user:, announce: "approved") do |row|
        next ["Keep the note under #{NOTE.max} characters"] if note.to_s.strip.length > NOTE.max

        # Things may have changed since it was asked for
        problems = [refusal(row.loan, row.kind)].compact.presence || LoanCreditEffects.for(row.kind).check(row)
        take_effect(row, user, note) if problems.empty?
        problems
      end
    end

    def reject(decision, user:, note: nil)
      close(decision, "rejected", from: %w[requested], user:, note:, announce: "rejected")
    end

    # A suggestion nobody agrees with. It isn't made again for the same cause
    def dismiss(decision, user:, note: nil)
      close(decision, "dismissed", from: %w[suggested], user:, note:)
    end

    # Taken back by whoever asked, or by CapHive (user: nil) when the reason for a suggestion has gone (E48, S17)
    def withdraw(decision, user:, note: nil)
      close(decision, "withdrawn", from: LoanCreditDecision::OPEN, user:, note:, reason_needed: false)
    end

    # Takes back an approved decision whose effect can be reversed
    def undo(decision, user:, note: nil)
      # Whoever asked for a restructure hears that it was taken back
      step(decision, from: %w[approved], user:, announce: ("undone" if decision.restructure?)) do |row|
        effect = LoanCreditEffects.for(row.kind)
        next ["#{row.label} can't be undone"] unless effect.respond_to?(:undo)

        problems = note_problems(note)
        next problems if problems.any?

        # It stops counting first, so the loan is worked out again without it
        row.update!(status: "undone", decision_note: note.strip)
        row.loan.forget_credit_history
        effect.undo(row, user:)
        settle(row)
        log(row.loan, "#{row.label} undone", describe(row), row.decision_note, user:)
        []
      end
    end

    # Why an approved decision can't be undone now, or nil
    def undo_refusal(decision)
      effect = LoanCreditEffects.for(decision.kind)
      return "#{decision.label} can't be undone" unless effect.respond_to?(:undo)

      effect.undo_refusal(decision) if effect.respond_to?(:undo_refusal)
    end

    # Why this kind can't be asked for on this loan, or nil. The Actions menu shows it, and it is checked again on saving
    def refusal(loan, kind)
      return "This isn't available yet" if LoanCreditEffects.for(kind).nil?
      return loan_refusal(loan) if loan_refusal(loan)

      case kind
      when "watch"
        if loan.credit_status == "watch" then "This loan is already on Watch"
        elsif loan.credit_status != "performing" then "This loan is #{loan.credit_label.downcase_first}, so Watch adds nothing"
        end
      when "restructure" then "New terms are waiting for approval. Decide on those first" if loan.latest_version&.submitted?
      when "default"
        if loan.in_default? then "This loan is already in default"
        elsif loan.interest_stopped? then "Interest has already stopped counting on this loan"
        end
      when "performing" then "This loan is already performing" if loan.credit_status == "performing"
      when "write_off" then "Only a loan in default can be written off. Mark it as Default first" unless loan.in_default? || loan.interest_stopped?
      end
    end

    # Why nothing at all can be asked for on this loan, or nil
    def loan_refusal(loan)
      return "This loan is closed" if loan.status == "closed"

      "No money has been lent on this loan yet" unless loan.status == "active"
    end

    # Watch, and Watch → Performing: a person decides, with no second one (S11)
    def immediate?(loan, kind) = kind == "watch" || (kind == "performing" && loan.credit_status == "watch")

    private

    # Under the locks. @return [Array<String>] why it can't be sent
    def send_off(row, loan, kind, attrs, key, user)
      return ["That suggestion is about another loan"] if row.loan_id != loan.id || row.kind != kind
      return [too_late(row)] if row.persisted? && !row.suggested?
      return [refusal(loan, kind)] if refusal(loan, kind)

      row.assign_attributes(attrs)
      row.assign_attributes(status: "requested", open_key: key, requested_by: user, requested_at: Time.current)
      row.effective_on ||= Time.zone.today
      problems = LoanCreditEffects.for(kind).check(row)
      problems = ["Give a reason"] if problems.empty? && row.reason.blank?
      return problems if problems.any?

      row.save!
      return [].tap { take_effect(row, user, nil) } if immediate?(loan, kind)

      log(loan, "#{row.label} sent for approval", nil, describe(row), user:)
      []
    end

    def take_effect(row, user, note)
      before = row.loan.credit_label
      # Approved first: what the effect works out must count it
      row.update!(status: "approved", open_key: nil, decided_by: user, decided_at: Time.current, decision_note: note.to_s.strip.presence)
      row.loan.forget_credit_history
      LoanCreditEffects.for(row.kind).apply(row, user:)
      # The price or the sale it made
      row.save! if row.changed?
      settle(row)
      status = "#{before} → #{row.loan.credit_label}" if row.loan.credit_label != before
      log(row.loan, "#{row.label} approved", nil, [describe(row), status, row.decision_note].compact.join(". "), user:)
    end

    # The position, and whether the loan is finished, with the decision counted
    def settle(row)
      row.loan.forget_credit_history
      LoanPositionRefresher.call(row.loan)
      LoanReceiptPoster.set_status(row.loan)
    end

    def close(decision, status, from:, user:, note:, announce: nil, reason_needed: true)
      step(decision, from:, user:, announce:) do |row|
        problems = reason_needed ? note_problems(note) : []
        next problems if problems.any?

        row.update!(status:, open_key: nil, decided_by: user, decided_at: Time.current, decision_note: note.to_s.strip.first(NOTE.max).presence)
        log(row.loan, "#{row.label} #{status}", describe(row), row.decision_note, user:)
        []
      end
    end

    # One step on a saved decision, while it is still in the expected status; the block returns its problems
    def step(decision, from:, user:, announce: nil)
      result = in_transaction(decision) do
        row = LoanCreditDecision.lock.find(decision.id)
        row.association(:loan).target = Loan.lock.find(row.loan_id)
        [row, row.status.in?(from) ? yield(row) : [too_late(row)]]
      end
      announce(result, announce, user) if announce && result.ok?
      result
    end

    # The block returns [decision, problems]; any problem, and nothing is kept.
    # row — what the result carries when the block doesn't finish
    def in_transaction(row)
      outer = LoanCreditDecision.connection.transaction_open?
      errors = []
      LoanCreditDecision.transaction(requires_new: true) do
        row, errors = yield
        raise ActiveRecord::Rollback if errors.any?
      end
      Result.new(decision: row, errors:)
    rescue LoanCreditEffects::Refused => e
      Result.new(decision: row, errors: [e.message])
    rescue ActiveRecord::RecordInvalid => e
      Result.new(decision: row, errors: e.record.errors.full_messages)
    rescue ActiveRecord::RecordNotDestroyed => e
      Result.new(decision: row, errors: e.record&.errors&.full_messages.presence || [e.message])
    rescue ActiveRecord::Deadlocked, ActiveRecord::LockWaitTimeout
      # The database may have dropped the caller's whole transaction with it, so the caller must hear of it
      raise if outer

      Result.new(decision: row, errors: ["Someone else is changing this loan. Try again"])
    end

    def note_problems(note)
      note.to_s.strip.length.in?(NOTE) ? [] : ["Give a reason (#{NOTE.min}–#{NOTE.max} characters)"]
    end

    # Someone was quicker, or the page is old
    def too_late(row)
      return "#{row.label} is still a suggestion. Ask for it first" if row.suggested?
      return "#{row.label} is already waiting for approval" if row.requested?

      who = " by #{row.decided_by.full_name}" if row.decided_by && !row.undone?
      "#{row.label} is already #{row.status_label.downcase}#{who}"
    end

    def blank(loan, kind, attrs) = LoanCreditDecision.new(entity_id: loan.entity_id, loan_id: loan.id, kind:, **attrs)

    # "₹2,40,00,000.00, from 31/03/2027: Settled at 40%"
    def describe(row)
      amount = if row.restructure? then row.restructure_words
               elsif row.amount_cents then FundLedgerFormat.money(row.amount_cents, row.loan.currency)
               end
      dates = ["from #{I18n.l(row.effective_on)}", ("to #{I18n.l(row.until_on)}" if row.until_on)].compact.join(" ")
      [[amount, dates].compact.join(", "), row.reason.presence].compact.join(": ")
    end

    # On the loan itself, in words
    def log(loan, what, before, after, user: nil)
      by = user ? { user: } : {}
      loan.audits.create!(action: "update", audited_changes: { what => [before, after] }, comment: what, **by)
    end

    def announce(result, what, user)
      ActiveRecord.after_all_transactions_commit { LoanCreditNotifier.announce(result.decision, what, by: user) }
    end
  end
end
