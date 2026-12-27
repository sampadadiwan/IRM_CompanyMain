# ⑤ How a loan looked when a restructure was sent, and what has changed since. An approver must see true figures, so a request
# whose loan has changed can't be approved: whoever asked checks it and sends it again (D-E).
# Worked example E-A — openspec/changes/debt-fund-management/phase4-restructure.md
class LoanRestructureSnapshot
  class << self
    # Kept with the request. Plain text and numbers, so it reads the same after the database
    def take(loan, plan)
      { "receipts" => live(loan).map(&:id), "draws" => draws(loan), "terms" => loan.active_version.id, "price" => price(loan), "owed" => plan.owed.to_s("F"),
        "dues" => plan.ticked.to_h { |payment| [payment.due.id.to_s, payment.income.to_s("F")] } }
    end

    # @return [String, nil] what changed, in one or two sentences
    def change(decision)
      was = decision.details.to_h["snapshot"] or return
      loan = decision.loan
      new_receipt(loan, was, decision) || reversed_receipt(loan, was) || other_change(loan, was, decision)
    end

    # Once per request, however many receipts follow. Call it when nothing is locked
    def tell(loan)
      decision = LoanCreditDecision.find_by(open_key: LoanCreditDecision.key_for(loan.id, "restructure"), status: "requested")
      return if decision.nil? || decision.out_of_date_at || change(decision).nil?
      # Marked before sending, and only one caller can mark it
      return if LoanCreditDecision.where(id: decision.id, out_of_date_at: nil).update_all(out_of_date_at: Time.current).zero?

      LoanCreditNotifier.announce(decision, "out_of_date", by: nil)
    end

    private

    def live(loan) = loan.loan_receipts.live.reload.to_a

    def draws(loan) = loan.loan_draws.reload.map { |draw| [draw.id, draw.drawn_on.iso8601, draw.amount_cents.to_i] }

    def price(loan) = LoanHoldingPrice.new(loan).current&.per_share_value_cents&.to_d&.to_s("F")

    def new_receipt(loan, was, decision)
      receipt = live(loan).find { |r| was["receipts"].exclude?(r.id) } or return
      amount = receipt.kind == "applied" ? receipt.on_account_cents.abs : receipt.gross_cents
      # The very payments this request is about
      paid = receipt.loan_receipt_matches.includes(:loan_due).map(&:loan_due).select { |due| was["dues"].key?(due.id.to_s) }
      dates = paid.map { |due| I18n.l(due.due_on) }.to_sentence
      ["#{money(amount, loan)} was received on #{I18n.l(receipt.received_on)}, after this was sent.",
       ("It paid the #{dates} interest that this request would #{decision.choice == 'add' ? 'add to the loan' : 'forgive'}." if paid.any?)].compact.join(" ")
    end

    def reversed_receipt(loan, was)
      gone = was["receipts"] - live(loan).map(&:id)
      receipt = loan.loan_receipts.find_by(id: gone) if gone.any?
      "The receipt of #{I18n.l(receipt.received_on)} was reversed after this was sent." if receipt
    end

    def other_change(loan, was, decision)
      return "A draw was recorded or corrected after this was sent." if draws(loan) != was["draws"]
      return "New terms were approved after this was sent." if loan.active_version.id != was["terms"]
      return "The loan’s value was changed after this was sent." if price(loan)&.to_d != was["price"]&.to_d

      plan = LoanRestructurePlan.of(decision)
      now = plan.ticked.to_h { |payment| [payment.due.id.to_s, payment.income] }
      "What the borrower owes was changed after this was sent." if plan.owed != was["owed"].to_d || now != was["dues"].transform_values(&:to_d)
    end

    def money(cents, loan) = FundLedgerFormat.money(cents, loan.currency)
  end
end
