# ⑦ The Filings tab of one US SPV: what it owes, its first sale (① propose, then a person confirms) and its details.
# Worked examples H1, H2, H12, E2, E3, E8, E11, E12, E27, X1, X2 — openspec/changes/us-spv-filings/business-rules.md
class SpvOfferingsController < ApplicationController
  before_action :set_offering
  # First sale decisions a person can take
  DECISIONS = %w[confirm change reject].freeze

  # The tab's frame
  def show
    @spv_filings = policy_scope(SpvFiling).where(fund_id: @fund.id).includes(:rule).in_order.to_a
    # The tab knows its SPV: no query per row for it
    @spv_filings.each { |filing| filing.association(:fund).target = @fund }
    @investor_counts = SpvSale.current.placed_counts([@fund.id])
    # E8 — named, so the reader knows whose KYC to complete
    @unplaced = SpvSale.current.unplaced.where(fund_id: @fund.id).joins(:capital_commitment)
                       .pluck("capital_commitments.investor_name", "capital_commitments.id")
  end

  # Filing details form
  def edit; end

  def update
    @offering.cik = params.dig(:spv_offering, :cik)
    @offering.offering_amount = params.dig(:spv_offering, :offering_amount).presence&.delete(",")
    if @offering.save
      saved("Filing details saved")
    else
      refused(@offering.errors.full_messages.to_sentence)
    end
  end

  # The form for another date, or for "not a sale"
  def new_first_sale
    @decision = decision
  end

  def first_sale
    @decision = decision
    result = case @decision
             when "reject" then SpvFirstSale.reject(@fund, user: current_user, reason: params[:reason].to_s.strip.truncate(400))
             when "confirm" then SpvFirstSale.confirm(@fund, user: current_user)
             else SpvFirstSale.confirm(@fund, user: current_user, date: read_date(params[:date]), reason: params[:reason].to_s.strip.truncate(400), entered: true)
             end
    if result.success?
      saved(@decision == "reject" ? "Signature marked as not a sale" : "First sale date saved")
    else
      refused(result.error)
    end
  end

  def new_close; end

  # E11 — no more amendments or renewals
  def close
    @offering.update!(closed_on: Time.zone.today, audit_comment: "Offering marked closed")
    SpvFilingSync.call(@fund)
    saved("Offering marked closed")
  end

  def refresh
    created = SpvFilingSync.call(@fund)
    saved(created.any? ? "Filings refreshed: #{created.size} new" : "Filings refreshed")
  end

  private

  def set_offering
    @fund = policy_scope(Fund).find_by(id: params[:fund_id]) || raise(Pundit::NotAuthorizedError)
    @offering = SpvOffering.for(@fund)
    @offering.fund = @fund
    authorize @offering, action_name == "edit" ? :update? : :"#{action_name.delete_prefix('new_')}?"
  end

  def decision
    DECISIONS.include?(params[:decision]) ? params[:decision] : "change"
  end

  def read_date(value)
    Date.iso8601(value.to_s)
  rescue Date::Error
    nil
  end

  def saved(message)
    @notice = message
    render "spv_filings/saved", formats: :turbo_stream
  end

  def refused(error)
    # One-click Confirm has no form to show the reason in, so it is a page alert
    if action_name == "first_sale" && @decision == "confirm"
      render turbo_stream: turbo_stream.update("user_alert", partial: "layouts/alerts", formats: :html, locals: { alert: error })
    else
      render turbo_stream: turbo_stream.update("spv_form_error", partial: "spv_filings/form_error", formats: :html, locals: { error: })
    end
  end
end
