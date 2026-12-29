# ⑤ The small popup on the Credit screen for a fund's loan settings: after how many days late CapHive suggests Default, and
# whether its periods are closed by month or by quarter.
# Worked examples H54, E47 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
class LoanSettingsController < ApplicationController
  include LoanContext

  before_action :set_fund
  before_action :load_setting
  after_action :verify_authorized

  def edit; end

  def update
    @setting.assign_attributes(params.require(:loan_setting).permit(:non_accrual_days, :close_frequency))
    return redirect_to(fund_loan_credit_path(@fund), notice: "Loan settings saved.") if @setting.save

    refused(@setting.errors.full_messages)
  rescue ActiveRecord::RecordNotUnique
    # The fund's first settings, saved by two people at once
    refused(["Someone has just saved these settings. Close this and look again"])
  end

  private

  def load_setting
    @setting = LoanSetting.for(@fund)
    authorize @setting, :update?
  end

  def refused(errors)
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.replace("loan_setting_form", partial: "loan_settings/form", locals: { fund: @fund, setting: @setting, errors: }), status: :unprocessable_content
      end
      format.html { redirect_to fund_loan_credit_path(@fund), alert: errors.to_sentence }
    end
  end
end
