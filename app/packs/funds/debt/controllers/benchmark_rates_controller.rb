# ② The dated rates floating loans reset to. Adding one also fills the payments that were waiting for it (E8).
class BenchmarkRatesController < ApplicationController
  include LoanContext

  before_action :set_fund
  after_action :verify_authorized

  def index
    authorize new_loan, :index?
    load_rates
    @rate = BenchmarkRate.new(benchmark: params[:benchmark].presence_in(BenchmarkRate::BENCHMARKS), rate_on: params[:rate_on])
  end

  def create
    # Both: the user may change this fund's loans, and the rate is the firm's own
    authorize new_loan, :create?
    sent = params.require(:benchmark_rate).permit(:benchmark, :rate_on, :rate_pct)
    # The same rate and date again corrects a mistake; the old figure stays in the audit trail
    @rate = BenchmarkRate.find_or_initialize_by(entity_id: @fund.entity_id, benchmark: sent[:benchmark], rate_on: LoanTerms.date(sent[:rate_on]))
    @rate.rate_pct = sent[:rate_pct]
    corrected = @rate.persisted?
    authorize @rate
    # The rate and the payments it changes are saved together, or not at all
    closed = LoanRateApplier.closed_refusal(@rate)
    saved = closed.nil? && BenchmarkRate.transaction { @rate.save.tap { |ok| LoanRateApplier.call(@rate) if ok } }
    if saved
      redirect_to fund_benchmark_rates_path(@fund), notice: corrected ? "Rate corrected. Unpaid payments were worked out again." : "Rate saved."
    else
      @rate.errors.add(:base, closed) if closed
      load_rates
      render :index, status: :unprocessable_content
    end
  end

  private

  def load_rates
    @pagy, @rates = pagy(policy_scope(BenchmarkRate).where(entity_id: @fund.entity_id).order(rate_on: :desc, benchmark: :asc))
    loan_breadcrumbs("Benchmark rates")
  end
end
