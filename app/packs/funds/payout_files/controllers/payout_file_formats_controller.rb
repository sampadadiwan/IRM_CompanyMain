# frozen_string_literal: true

# ① ② Fund › Payout File Format: set up the fund's one payout file format and confirm another person's change.
# Thin: loads the fund through its policy scope, authorizes, and hands the save to PayoutFileFormat#save_change.
# openspec/changes/distribution-payout-files/design.md (cards ① ②) · lld.md "Controllers, Params and Responses"
class PayoutFileFormatsController < ApplicationController
  include FundsHelper

  before_action :set_fund
  before_action :set_payout_file_format

  # GET /funds/:fund_id/payout_file_format/edit — H1 (unset fund), E1 (non-USD), E19 (maker's greyed Confirm)
  def edit
    authorize @payout_file_format
    fund_bread_crumbs("Payout File Format")
  end

  # PATCH /funds/:fund_id/payout_file_format — H2, H4, E9, E17; X1–X8 render the form with errors
  def update
    authorize @payout_file_format
    @payout_file_format.assign_attributes(payout_file_format_params)

    if @payout_file_format.save_change(by: current_user)
      notice = @payout_file_format.awaiting? ? "Saved — awaiting confirmation by another approver." : "Saved — no changes to confirm."
      redirect_to edit_fund_payout_file_format_path(@fund), notice:
    else
      fund_bread_crumbs("Payout File Format")
      render :edit, status: :unprocessable_content
    end
  rescue ActiveRecord::RecordNotUnique
    # Two people saved this fund's first format at once: the other save won (one format per fund)
    redirect_to edit_fund_payout_file_format_path(@fund), alert: "Someone else just saved this fund's payout file format. Check it and save your change again."
  end

  # PATCH /funds/:fund_id/payout_file_format/confirm — H7, H9; X17–X19 are refused by the policy
  def confirm
    # X19 — someone who may open the page is told why there is nothing to do; everyone else is refused below
    authorize @payout_file_format, :edit?
    return redirect_to(edit_fund_payout_file_format_path(@fund), alert: "Nothing to confirm — this format is active.") unless @payout_file_format.awaiting?

    authorize @payout_file_format
    only_approver = policy(@payout_file_format).only_approver_confirm?
    result = @payout_file_format.confirm!(by: current_user, only_approver:, seen_version: params[:seen_version].presence)
    path = edit_fund_payout_file_format_path(@fund)
    case result
    when true then redirect_to path, notice: "Payout file format confirmed."
    # X38 — saved again after the popup opened: nothing confirmed, look at the changes again
    when :changed then redirect_to path, alert: "The format was changed again after you opened Confirm. Nothing was confirmed — check the changes and confirm again."
    # Another approver confirmed it a moment earlier
    else redirect_to path, alert: "Nothing to confirm — this format is active."
    end
  end

  private

  # X31 — another firm's fund is never found: the fund comes through the user's fund scope
  def set_fund
    @fund = policy_scope(Fund).find(params[:fund_id])
  end

  # The saved format, or a new pre-filled one (H1). Confirm needs a saved format.
  def set_payout_file_format
    saved = policy_scope(PayoutFileFormat).find_by(fund_id: @fund.id)
    raise ActiveRecord::RecordNotFound if saved.nil? && action_name == "confirm"

    @payout_file_format = saved || PayoutFileFormat.build_for(@fund)
  end

  # Security items 3, 19 — never status, maker/confirmer, entity or fund (X20)
  def payout_file_format_params
    permitted = params.require(:payout_file_format)
                      .permit(:kind, :bank_routing_number, :bank_name, :company_id, :company_name, :entry_description,
                              :routing_source, :offset_debit, :offset_account_number,
                              account_type_map: {}, account_type_rows: %i[type choice])
    # The page sends account types by position (a type's name may hold "[" or "]", which a param key cannot)
    rows = permitted.delete(:account_type_rows)
    permitted[:account_type_map] = rows.values.to_h { |row| [row[:type].to_s, row[:choice].to_s] } if rows.present?
    # The other kind's settings are hidden on the page: a save never changes them
    kind = permitted[:kind].presence || @payout_file_format.kind
    PayoutFileFormat.other_kind_settings(kind).each { |key| permitted.delete(key) }
    # H4 — the stored fund account is never sent back to the page; a blank box keeps it
    permitted.delete(:offset_account_number) if permitted[:offset_account_number].blank? && @payout_file_format.offset_account_number.present?
    permitted
  end
end
