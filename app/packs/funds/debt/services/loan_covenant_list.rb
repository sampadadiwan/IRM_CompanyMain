# ⑤ The covenants of some loans with where each stands: its latest result, tests still without an answer, and its waiver.
# Three queries however many loans. Most urgent first.
# Worked examples H47–H50, E44, E45, E50, X34 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
class LoanCovenantList
  # A stored result in words. What a promise calls them is LoanCovenantsHelper's
  RESULTS = { "pass" => "Pass", "warning" => "Early warning", "breach" => "Breach", "missing" => "Result missing", "untestable" => "Can't be tested" }.freeze
  # state: what the badge shows. gaps: tests nobody has answered. waiver: the newest one asked for or approved
  Row = Struct.new(:covenant, :loan, :latest, :gaps, :waiver, :state, keyword_init: true)

  ORDER = %w[breach missing untestable due warning waived pass not_due ended].freeze

  # Shown as waived only while the waiver runs; the failed result itself never changes (H49, E44)
  def self.waived?(test, on: Time.zone.today) = test.result == "breach" && test.waived_until.present? && test.waived_until >= on

  def initialize(loans, user:, on: Time.zone.today)
    @loans = Array(loans).index_by(&:id)
    @user = user
    @on = on
  end

  # Covenants still tested, then those stopped
  def rows
    @rows ||= covenants.map { |covenant| row(covenant) }.sort_by do |row|
      date = (row.latest&.fix_by if row.state == "breach") || row.covenant.next_test_on || Date.new(9999, 1, 1)
      [ORDER.index(row.state), date, row.loan.borrower_name.downcase, row.covenant.id]
    end
  end

  def current = rows.reject { |row| row.state == "ended" }

  def ended = rows.select { |row| row.state == "ended" }

  private

  def covenants = @covenants ||= Pundit.policy_scope!(@user, LoanCovenant).where(loan_id: @loans.keys).order(:id).to_a

  def row(covenant)
    list = tests.fetch(covenant.id, [])
    latest = list.max_by(&:test_on)
    Row.new(covenant:, loan: @loans.fetch(covenant.loan_id), latest:, gaps: list.select { |t| t.result.in?(LoanCovenantRecorder::GAPS) }, waiver: latest && waivers[latest.id], state: state(covenant, latest))
  end

  def state(covenant, latest)
    return "ended" if covenant.ended_on
    # An old pass must not hide a test that is waiting for its result, but a breach or a gap stays in front
    return "due" if covenant.next_test_on && covenant.next_test_on <= @on && (latest.nil? || latest.result.in?(%w[pass warning]))
    return "not_due" if latest.nil?

    self.class.waived?(latest, on: @on) ? "waived" : latest.result
  end

  # The latest counting result of each covenant, and every gap. Not the whole history
  def tests
    @tests ||= begin
      counting = LoanCovenantTest.counting.where(loan_covenant_id: covenants.map(&:id))
      counting.newest.or(counting.where(result: LoanCovenantRecorder::GAPS)).to_a.group_by(&:loan_covenant_id)
    end
  end

  # { test id => decision }: the newest wins
  def waivers
    @waivers ||= begin
      ids = tests.values.flatten.select { |t| t.result == "breach" }.map(&:id)
      ids.empty? ? {} : LoanCreditDecision.where(kind: "waiver", status: %w[requested approved], loan_covenant_test_id: ids).order(:id).index_by(&:loan_covenant_test_id)
    end
  end
end
