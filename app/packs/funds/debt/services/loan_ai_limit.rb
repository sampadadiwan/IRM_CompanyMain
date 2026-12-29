# How many times the loan agents may use the firm's AI: 30 runs a person an hour and 200 a firm a day, shared by the
# four agents (Loan Setup, Loan Receipts, Loan Covenants, Loan Review). Ask `refusal` before starting a run, then
# `count!` once for it. The counters live in Rails.cache, as OtpSmsRateLimiter's do.
# Worked example X32 — openspec/changes/debt-fund-management/business-rules.md#4-describing-a-loan-in-words--phase-3
module LoanAiLimit
  PER_USER_HOUR = 30
  PER_FIRM_DAY = 200

  module_function

  # @param instead [String] what the person can do without AI on the page that asks
  # @return [String, nil] why this person can't start another run now, or nil
  def refusal(user, instead: "type the terms")
    # X32
    return "You've reached the limit for now. Try again in an hour, or #{instead}" if Rails.cache.read(user_key(user)).to_i >= PER_USER_HOUR
    # Waiting an hour wouldn't help here, so it says when it would
    return "Your firm has reached today's limit. Try again tomorrow, or #{instead}" if Rails.cache.read(firm_key(user)).to_i >= PER_FIRM_DAY

    nil
  end

  # One run, whether or not it works: a failed call costs too. The hour starts with the first run counted
  def count!(user)
    Rails.cache.increment(user_key(user), 1, expires_in: 1.hour)
    Rails.cache.increment(firm_key(user), 1, expires_in: 48.hours)
    nil
  end

  def user_key(user) = "loan_ai:user:#{user.id}"
  # The date is in the key, so each day starts from none
  def firm_key(user) = "loan_ai:firm:#{user.entity_id}:#{Time.zone.today.iso8601}"
end
