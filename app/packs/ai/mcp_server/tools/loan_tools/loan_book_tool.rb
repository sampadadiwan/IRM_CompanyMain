# frozen_string_literal: true

# MCP tool: a fund's loan book as a whole: shares, value against what is owed, maturities, losses, a change of rate (LoanBook).
class LoanBookTool < ApplicationMcpTool
  extend McpLoanSupport

  ontology "loan_book"

  def self.call(server_context:, fund_id: nil, view: nil, rate_change_points: nil)
    # X-MD — an unknown view is refused, never read as the usual one
    problem = unknown_value("view", view, LoanBook::VIEWS) || points_problem(rate_change_points)
    return error(problem) if problem

    user = server_context[:user]
    fund, message = LoanLookup.fund_for(self, user, fund_id)
    return error(message) unless fund

    json(LoanBook.new(user, fund).call(view.presence || "borrowers", points: rate_change_points || 1))
  end

  def self.points_problem(points)
    return if points.nil?

    number = Float(points, exception: false)
    "rate_change_points must be a number of percentage points between -#{LoanBook::MOST_POINTS} and #{LoanBook::MOST_POINTS}, such as 1 or -0.5" unless number&.abs&.between?(0, LoanBook::MOST_POINTS) && !number.zero?
  end
end
