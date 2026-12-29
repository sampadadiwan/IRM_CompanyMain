# ⑧ What the three borrowing controllers share: the blank facility their access is asked on, where saving goes, and a
# refused form drawn again in the popup.
module FundBorrowingContext
  extend ActiveSupport::Concern

  private

  def blank_facility = FundFacility.new(fund: @fund, entity_id: @fund.entity_id, currency: @fund.currency)

  # Through the user's policy scope, so another firm's id is simply not found
  def load_facility(id)
    @facility = policy_scope(FundFacility).find(id)
    @fund = @facility.fund
    authorize @facility, :record?
  end

  def load_borrowing(id)
    @borrowing = policy_scope(FundBorrowing).find(id)
    @facility = @borrowing.fund_facility
    @fund = @facility.fund
    authorize @borrowing, :record?
  end

  def borrowing_path = fund_fund_facilities_path(@fund)

  def refuse_borrowing(form_id, partial, locals, errors)
    respond_to do |format|
      format.turbo_stream { render turbo_stream: turbo_stream.replace(form_id, partial: "#{controller_name}/#{partial}", locals: locals.merge(errors:)), status: :unprocessable_content }
      format.html { redirect_to borrowing_path, alert: errors.to_sentence }
    end
  end

  # What is drawn and left on the facility now, for the green bar
  def standing
    drawn = @facility.drawn_cents
    "#{FundLedgerFormat.money(drawn, @facility.currency)} drawn, #{FundLedgerFormat.money([@facility.limit_cents - drawn, 0].max, @facility.currency)} available."
  end
end
