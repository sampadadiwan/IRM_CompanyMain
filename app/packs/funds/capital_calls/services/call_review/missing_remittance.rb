# frozen_string_literal: true

# Why one commitment has no remittance in a call: the first reason that applies, in the order the call decides who
# takes part (CapitalCall#participating_commitments, #missing_remittance_commitments).
#
#   CallReview::MissingRemittance.new(call, commitment).call
#   # => { reason: "close_not_in_call", detail: "Priya Nair's commitment is in Second Close; Drawdown 3 covers First Close", … }
#
# An Upload call has no generator: its missing rows are the upload's failed rows, which name a row, not an investor,
# so they are listed for the user to recognise (E30).
# Worked examples H6, H7, E27–E31 — openspec/changes/add-support-assistant-capital-calls/business-rules.md § 3
module CallReview
  class MissingRemittance
    include Formatting

    def initialize(call, commitment)
      @call = call
      @commitment = commitment
    end

    def call
      { investor: @commitment.investor_name, folio_id: @commitment.folio_id, call: @call.name, **reason,
        commitment_link: commitment_link(@commitment.id), call_link: call_link(@call) }.compact
    end

    private

    def reason
      remittance_id = @call.capital_remittances.where(capital_commitment_id: @commitment.id).pick(:id)
      # E29 — it is there
      return { reason: "has_remittance", detail: "#{name} has a remittance in #{@call.name}", view_link: remittance_link(remittance_id) } if remittance_id
      return upload_reason if @call.call_basis == "Upload"
      # E27 — left out on purpose when the call was made
      return excluded if @call.excluded_commitment_ids.include?(@commitment.id)
      # H6 — the call covers other closes
      return close_not_in_call unless in_closes?
      # E28 — nothing to call from
      return zero_commitment unless @commitment.committed_amount_cents.to_i.positive? && @commitment.folio_committed_amount_cents.to_i.positive?
      # E31 — the call has none at all yet
      return none_created if @call.capital_remittances.none?

      # H7 — takes part, but was not generated (committed after the remittances were made, or generation stopped)
      { reason: "not_generated",
        detail: "#{name} takes part in #{@call.name} but has no remittance yet; commitments added after the remittances were made are not picked up by themselves",
        what_to_do: "Press Generate Remittances (Actions menu) on #{@call.name}; it creates only the missing ones" }
    end

    def name = @commitment.investor_name

    def in_closes?
      closes = Array(@call.fund_closes)
      closes.empty? || closes.include?("All") || closes.include?(@commitment.fund_close)
    end

    def excluded
      { reason: "excluded", detail: "#{name} was excluded from #{@call.name} when it was created",
        what_to_do: "Exclusions cannot be changed after a call is created; make a separate call if #{name} should pay" }
    end

    def close_not_in_call
      { reason: "close_not_in_call",
        detail: "#{name}'s commitment is in #{@commitment.fund_close.presence || 'no close'}; #{@call.name} covers #{Array(@call.fund_closes).to_sentence}" }
    end

    def zero_commitment
      { reason: "zero_commitment", detail: "#{name}'s committed amount is zero, so there is nothing to call" }
    end

    def none_created
      { reason: "none_created",
        detail: "#{@call.name} has no remittances at all yet: they may still be being created, or creating them stopped",
        what_to_do: "Look again in a few minutes; if there are still none, press Generate Remittances on #{@call.name}" }
    end

    # E30 — the call's uploads' failed rows, at most MAX_NAMES
    def upload_reason
      uploads = ::ImportUpload.where(owner_type: "CapitalCall", owner_id: @call.id).where("failed_row_count > 0").order(id: :desc)
      upload = uploads.first
      unless upload
        return { reason: "not_uploaded",
                 detail: "#{@call.name} is an Upload call and #{name} was not in any of its uploads that succeeded",
                 what_to_do: "Add #{name} to the remittance sheet and upload it from the Remittances tab" }
      end

      rows = Array(upload.row_errors).first(MAX_NAMES).map { |error| { row: error["row"], message: error["message"] } }
      { reason: "upload_rows_failed",
        detail: "#{@call.name} is an Upload call; its upload has #{upload.failed_row_count} failed #{'row'.pluralize(upload.failed_row_count)}. " \
                "An upload's errors name rows, not investors: check whether one of these was #{name}'s",
        failed_rows: rows, upload_link: "/import_uploads/#{upload.id}",
        what_to_do: "Fix the rows in the sheet and upload them again" }
    end
  end
end
