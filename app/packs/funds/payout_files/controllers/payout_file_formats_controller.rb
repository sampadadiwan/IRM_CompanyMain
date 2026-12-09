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

  # POST /funds/:fund_id/payout_file_format/template_columns — H5, H6, E11–E14, X9–X11: reads the uploaded (or stored)
  # template's header row and answers with the mapping table and its example row, without saving anything
  def template_columns
    authorize @payout_file_format, :update?
    # kind too: a new USD fund's format starts as NACHA, and the bank-code example reads the template's fields only
    # when the format is a bank template
    @payout_file_format.assign_attributes(payout_file_format_params.slice(:kind, :template, :header_row, :column_mappings))
    @template_error = nil
    begin
      template = @payout_file_format.template
      raise TemplateColumnReader::Unreadable, TemplateColumnReader::WRONG_FILE unless template

      TemplateColumnReader.check_file!(filename: template.original_filename, size: template.size)
      @columns = template.open { |io| TemplateColumnReader.call(io:, ext: @payout_file_format.template_extension, header_row: @payout_file_format.header_row)[:columns] }
    rescue TemplateColumnReader::Unreadable => e
      @template_error = e.message
      @columns = []
    end
    render turbo_stream: turbo_stream.replace("payout_mapping_table", partial: "payout_file_formats/mapping_table",
                                                                      locals: { format: @payout_file_format, columns: @columns, error: @template_error })
  end

  # GET /funds/:fund_id/payout_file_format/template — the stored bank template, as uploaded
  def download_template
    authorize @payout_file_format, :edit?
    stored = @payout_file_format.template
    raise ActiveRecord::RecordNotFound unless @payout_file_format.persisted? && stored

    send_data stored.open(&:read), filename: stored.original_filename, type: stored.mime_type || "application/octet-stream", disposition: "attachment"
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
                              :routing_source, :offset_debit, :offset_account_number, :template, :header_row,
                              account_type_map: {}, account_type_rows: %i[type choice],
                              column_mappings: %i[column index source value format]).to_h
    # (a plain hash from here: a Hash put back into Parameters comes out unpermitted, and the model keeps it as is)
    # The page sends account types by position (a type's name may hold "[" or "]", which a param key cannot)
    rows = permitted.delete(:account_type_rows)
    permitted[:account_type_map] = rows.values.to_h { |row| [row[:type].to_s, row[:choice].to_s] } if rows.present?
    # The bank template: a blank file box keeps the stored one (and a NACHA save never stores one); the fillings
    # come as a list by position
    kind = permitted[:kind].presence || @payout_file_format.kind
    permitted.delete(:template) if permitted[:template].blank? || kind == "nacha"
    permitted[:column_mappings] = mappings_from(permitted[:column_mappings]) if permitted.key?(:column_mappings)
    # The other kind's settings are hidden on the page: a save never changes them
    PayoutFileFormat.other_kind_settings(kind).each { |key| permitted.delete(key) }
    # H4 — the stored fund account is never sent back to the page; a blank box keeps it
    permitted.delete(:offset_account_number) if permitted[:offset_account_number].blank? && @payout_file_format.offset_account_number.present?
    permitted
  end

  # D2 — each column's filling as stored: {column, index, source, value, format}. "routing|field:x" (one choice on
  # the page) is the routing source with its field; value is kept for a fixed value only, format where it applies.
  def mappings_from(rows)
    list = rows.respond_to?(:values) ? rows.values : Array(rows)
    list.filter_map do |row|
      row = row.to_h.stringify_keys
      source, routing_field = row["source"].to_s.split("|", 2)
      # Blank columns are not stored: a 75-column bank template with 6 filled is 6 fillings, not 75
      next if source == "blank"

      format = routing_field.presence || row["format"].presence
      mapping = { "column" => row["column"].to_s.first(100), "index" => row["index"].to_i, "source" => source }
      mapping["value"] = row["value"].to_s if source == "fixed"
      mapping["format"] = format if format && %w[routing account_type effective_date].include?(source)
      mapping
    end
  end
end
