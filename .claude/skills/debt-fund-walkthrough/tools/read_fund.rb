# Reads everything a debt fund walkthrough needs and prints it as one JSON document. Run through read.sh, which sets
# FUND_ARG (an id or part of a name) and EMAIL_ARG (whose view to take, or "") above this line.
#
# It calls the same lookups the assistant uses, which call the services behind the loan screens, so its figures are the
# ones on screen. Rails refuses every write while it runs.
class WalkthroughReader
  MAX_LOANS = 30

  def run
    fund = find_fund
    @user = viewer(fund)
    out = { "read_at" => Time.zone.now.iso8601, "today" => Time.zone.today.iso8601, "environment" => Rails.env.to_s, "base_url" => Rails.env.development? ? "http://localhost:3001" : ENV.fetch("BASE_URL", nil),
            "read_as" => { "name" => @user.full_name, "roles" => @user.roles.pluck(:name).uniq }, "fund" => ask(GetFundDetailsTool, fund_id: fund.id) }
    out["loans"] = ask(ListLoansTool, fund_id: fund.id, limit: 100)
    out["attention"] = ask(ListLoanAttentionTool, fund_id: fund.id)
    out["overdue"] = ask(ListLoanPaymentsTool, fund_id: fund.id, status: "overdue")
    out["upcoming"] = ask(ListLoanPaymentsTool, fund_id: fund.id, status: "upcoming", limit: 8)
    out["period_now"] = ask(GetLoanPeriodCloseTool, fund_id: fund.id)
    # The newest period that is closed already, whatever is in progress
    closed = LoanPeriodClose.where(fund_id: fund.id, status: "closed").maximum(:period_to)
    out["period_closed"] = ask(GetLoanPeriodCloseTool, fund_id: fund.id, period_to: closed.iso8601) if closed
    out["income"] = ask(GetLoanIncomeTool, fund_id: fund.id)
    out["borrowing"] = ask(GetFundBorrowingTool, fund_id: fund.id)
    out["ratios"] = ask(ListFundRatiosTool, fund_ids: [fund.id], scope: "latest")
    ids = Array(out.dig("loans", "loans")).pluck("loan_id")
    out["each_loan"] = ids.first(MAX_LOANS).map { |id| ask(GetLoanTool, loan_id: id) }
    out["loans_not_read"] = ids.drop(MAX_LOANS)
    # One late payment, or the next one: "why does it owe exactly that?"
    payment = Array(out.dig("overdue", "payments")).last || Array(out.dig("upcoming", "payments")).first
    out["one_payment_explained"] = ask(ExplainLoanPaymentTool, loan_id: payment["loan_id"], due_on: payment["due_on"]) if payment
    out
  end

  private

  def find_fund
    raise "This environment has no debt funds yet: the code isn't deployed there" unless defined?(Loan) && Loan.table_exists?

    found = FUND_ARG.match?(/\A\d+\z/) ? Fund.where(id: FUND_ARG) : Fund.where("funds.name LIKE ?", "%#{Fund.sanitize_sql_like(FUND_ARG)}%")
    funds = found.unscope(:order).includes(:entity).limit(20).to_a
    funds = funds.select { |fund| LoanPolicy.enabled?(fund) } if funds.many?
    raise "No fund matches #{FUND_ARG}" if funds.empty?
    raise "More than one fund matches. Choose an id: #{funds.map { |fund| "#{fund.id} #{fund.name} (#{fund.entity.name})" }.join('; ')}" if funds.many?
    raise "#{funds.first.name} has no loans: Loans is off for the fund or the firm" unless LoanPolicy.enabled?(funds.first)

    funds.first
  end

  # The screens differ by person, so the walkthrough takes one real employee's view: the one asked for, or an administrator
  def viewer(fund)
    staff = User.where(entity_id: fund.entity_id, active: true)
    staff = staff.where(email: EMAIL_ARG) unless EMAIL_ARG.empty?
    seen = staff.order(:id).limit(200).select { |user| LoanPolicy.new(user, Loan.new(fund:, entity_id: fund.entity_id)).index? && FundPolicy.new(user, fund).show? }
    seen.find { |user| user.has_role?(:company_admin) } || seen.first || raise("Nobody #{'with that email ' unless EMAIL_ARG.empty?}at #{fund.entity.name} can see this fund's loans")
  end

  # A lookup's answer, or what went wrong in its place: one failure must not lose the rest
  def ask(tool, **args)
    text = tool.call(**args, server_context: { user: @user, entity: @user.entity }).content.pluck(:text).join
    JSON.parse(text)
  rescue JSON::ParserError then { "message" => text }
  rescue StandardError => e then { "failed" => "#{e.class}: #{e.message.to_s[0, 300]}" }
  end
end

begin
  answer = ActiveRecord::Base.while_preventing_writes { WalkthroughReader.new.run }
  puts "WALKTHROUGH_JSON#{answer.to_json}"
rescue StandardError => e
  puts "WALKTHROUGH_ERROR#{e.message}"
end
