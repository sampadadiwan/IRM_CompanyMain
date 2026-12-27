# frozen_string_literal: true

# Makes a call's notices, as its Generate Documents button does. Only the missing ones: a notice someone may have read is never replaced (D16, H5).
class JarvisGenerateCallNotices < JarvisCallAction
  KEY = "generate_call_notices"
  LABEL = "Make the call notices"
  ABOUT = "makes the notice of every investor in a call who has none yet. Nobody is emailed: a person reads and approves them first."
  FIELDS = [CALL].freeze
  def self.resumes? = true

  def problem
    return call_problem if call_problem
    return "#{call.name} is already approved, so notices can't be made for it." unless policy_allows?(call, :generate_docs?)
    return "Investors are not emailed notices for #{call.name}, so there is nothing to make." if notices_not_applicable?(call)
    return "The amounts of #{call.name} are still being worked out. Try again in a minute." if amounts_missing?

    template_problem || (nobody if missing.empty?)
  end

  def preview
    left_out = commitments - eligible
    { "icon" => "file-text", "tone" => "blue", "title" => "Make #{count_of(missing.size, 'notice')} for #{call.name}",
      "desc" => "With #{names(templates.map { |template| "\"#{template.name}\"" })}. Read and approve them before the call is approved.",
      "notes" => [("No notice for #{names(investors(left_out))}: their KYC is missing or not verified." if left_out.any?),
                  ("Sign-offs already given on later steps of the call's journey are asked for again, and those people are emailed." if on_journey? && generated_notices(call).exists?)].compact,
      "expect" => { "notices" => missing.size }, "sources" => [call_source] }
  end

  def apply
    if generated_notices(call).exists?
      remittances(call).where(capital_commitment_id: missing).pluck(:id).each { |id| CapitalRemittanceDocJob.perform_later(call.id, id, user.id) }
    else
      CapitalRemittanceDocJob.perform_later(call.id, nil, user.id)
    end
    call
  end

  def waiting_for(_record, shown = {})
    expected = shown.dig("expect", "notices").to_i
    # Never below nothing made: a folio added since is not one of these
    "#{[expected - missing.size, 0].max} of #{expected} notices made." if missing.any?
  end

  # E1 — for whom
  def figures = from_step?("capital_call_id") ? {} : { "missing" => missing.sort }

  private

  def templates = @templates ||= call.fund.documents.templates.where(owner_tag: "Call Template").order(:id).to_a

  # E11 — tested before step 1, not found out after the call exists
  def template_problem
    return "#{call.fund.name} has no call notice template. Add one on the fund's Documents tab." if templates.empty?

    templates.each do |template|
      next unless template.word_document?

      check = TemplateCheck.current_or_check!(template, source: "assistant", user:)
      return "The notice template \"#{template.name}\" can't be used: #{check.stop_reason}. Open its Template check on the fund's Documents tab." if check&.stops_generation?
    rescue StandardError
      return "The notice template \"#{template.name}\" can't be read. Upload it again on the fund's Documents tab."
    end
    nil
  end

  # Commitment ids, so that a call still to be made and one that exists are worked out alike
  def commitments
    @commitments ||= begin
      skipped = skip_doc_gen_commitment_ids(call)
      ids = promised_call? ? call.participating_commitments.unscope(:order).pluck(:id) : remittances(call).pluck(:capital_commitment_id)
      ids.uniq - skipped
    end
  end

  # Document#allows_generation_for?, for all of them at once
  def eligible
    @eligible ||= begin
      with_kyc = CapitalCommitment.unscope(:order).where(id: commitments).joins(:investor_kyc)
      with_kyc = with_kyc.where(investor_kycs: { verified: true }) if templates.all?(&:require_kyc_verified)
      with_kyc.pluck(:id)
    end
  end

  def missing
    return eligible if promised_call?

    eligible - remittances(call).where(id: generated_notices(call).select(:owner_id)).pluck(:capital_commitment_id)
  end

  def nobody
    return "Every investor in #{call.name} already has a notice." if eligible.any?

    "No notice can be made for #{call.name}: no investor in it has a verified KYC."
  end

  def investors(ids) = CapitalCommitment.unscope(:order).where(id: ids).distinct.order(:investor_name).pluck(:investor_name)
end
