# "IO to SPV": the preview (new), confirm (create), status (show) and undo (destroy). design ④ ⑤ ⑥
class SpvConversionsController < ApplicationController
  before_action :set_opportunity, only: %i[new create]
  before_action :set_conversion, only: %i[show destroy requeue]

  # The preview: computes and shows, writes nothing (E5)
  def new
    build_preview
  end

  def create
    # E12 — a repeated confirm goes to the one already made or being made
    return redirect_to spv_conversion_path(@io.spv_conversion) if @io.spv_conversion

    build_preview
    # X14 — a blocker that arose since the preview was opened is shown on it
    return render :new, status: :unprocessable_entity unless @plan.creatable?

    conversion = insert_conversion
    # E12 — a simultaneous submit loses on the unique index
    return redirect_to spv_conversion_path(@io.spv_conversion) if conversion.nil?

    SpvConversionJob.perform_later(conversion.id)
    redirect_to spv_conversion_path(conversion)
  end

  def show
    @lines_count = @conversion.spv_conversion_lines.count
    # E27 — members with no login were not told; a deleted fund's are not listed
    fund = @conversion.fund
    @without_login = @conversion.completed? && fund && !fund.deleted? ? SpvMembersWithoutLogin.for(fund) : []
  end

  # A job that never ran can be queued again; the job acts on pending only
  def requeue
    SpvConversionJob.perform_later(@conversion.id) if @conversion.stale?
    redirect_to spv_conversion_path(@conversion), notice: "SPV creation queued again."
  end

  # Undo (design ⑥)
  def destroy
    io = @conversion.investment_opportunity
    fund = @conversion.fund
    result = SpvConversionUndo.call(@conversion, user: current_user)
    # see_other: after a DELETE a 302 would be followed with DELETE again, onto the opportunity or the fund
    if result.success?
      redirect_to investment_opportunity_path(io), notice: "SPV creation undone.", status: :see_other
    else
      redirect_to fund_path(fund), alert: result.error, status: :see_other
    end
  end

  private

  def set_opportunity
    @io = InvestmentOpportunity.find(params[:investment_opportunity_id])
    authorize SpvConversion.new(investment_opportunity: @io, entity_id: @io.entity_id), :create?
    @bread_crumbs = { Opportunities: investment_opportunities_path, @io.company_name.to_s => investment_opportunity_path(@io), 'Create SPV': nil }
  end

  def set_conversion
    @conversion = SpvConversion.find(params[:id])
    authorize @conversion
    io = @conversion.investment_opportunity
    @bread_crumbs = { Opportunities: investment_opportunities_path, io.company_name.to_s => investment_opportunity_path(io), SPV: nil }
  end

  # The inputs of the preview, with their defaults
  def build_preview
    # The SPV is made in the template's firm, so only templates of the opportunity's own firm: a group company's
    # admin also reaches opportunities of its child firms
    @templates = policy_scope(SpvTemplate).active.where(entity_id: @io.entity_id).order(:name).to_a
    # X7 — another firm's template id is simply not among them
    @template = @templates.find { |t| t.id == params[:spv_template_id].to_i } || @templates.first
    @fund_name = params.key?(:fund_name) ? params[:fund_name] : "#{@io.company_name} SPV"
    @commitment_date = params.key?(:commitment_date) ? parse_date(params[:commitment_date]) : Time.zone.today
    @plan = SpvConversionPlan.build(io: @io, template: @template, fund_name: @fund_name, commitment_date: @commitment_date)
  end

  def parse_date(value)
    Date.iso8601(value.to_s)
  rescue Date::Error
    nil
  end

  # The unique active_io_id is the guard against a double submit (D2); nil when another got there first
  def insert_conversion
    SpvConversion.transaction do
      # A completed conversion whose fund support deleted still holds the pointer: release it
      @io.spv_conversions.completed.where.not(active_io_id: nil).where.not(fund_id: Fund.select(:id)).find_each do |stale|
        stale.update!(active_io_id: nil)
      end
      SpvConversion.create!(entity_id: @io.entity_id, investment_opportunity: @io, active_io_id: @io.id, user: current_user,
                            spv_template: @template, fund_name: @plan.fund_name, commitment_date: @commitment_date)
    end
  rescue ActiveRecord::RecordNotUnique
    nil
  end
end
