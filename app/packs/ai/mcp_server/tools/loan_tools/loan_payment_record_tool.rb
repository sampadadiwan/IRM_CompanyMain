# frozen_string_literal: true

# MCP tool: how each borrower has paid so far: on time, late, part paid, unpaid (LoanPaymentRecord).
class LoanPaymentRecordTool < ApplicationMcpTool
  extend McpLoanSupport

  ontology "loan_payment_record"

  def self.call(server_context:, fund_id: nil, borrower: nil)
    user = server_context[:user]
    fund, message = LoanLookup.fund_for(self, user, fund_id)
    return error(message) unless fund

    # The fund is already checked, so only the borrower is looked for
    loans, message = borrower.present? ? asked_loans(user, fund_id: fund.id, borrower:) : [visible_loans(user, fund), nil]
    return error(message) unless loans

    json(LoanPaymentRecord.new(user, fund).call(loans))
  end
end
