# Purpose: To send a document for e-signing to Digio
class EsignJob < ApplicationJob
  def perform(document_id, user_id = nil, folder_id: nil)
    Chewy.strategy(:sidekiq) do
      if folder_id.present?
        send_documents_for_esign(folder_id, user_id)
      else
        doc = Document.find(document_id)
        process_document(doc, user_id)
      end
    end
  end

  def process_document(doc, user_id = nil)
    # X8 — every way of sending ends here (button, folder, bulk action, resend), so the US SPV eligibility gate is
    # asked again: the member it holds back is named, the others go out
    refusal = SpvEligibility.esign_refusal(doc)
    if refusal
      Rails.logger.info { "[EsignJob] document #{doc.id} not sent: its member is not eligible" }
      send_notification(ERB::Util.html_escape(refusal), user_id, :danger) if user_id.present?
      return
    end

    result = EsignHelper.new(doc, user_id:).sign
    if result.success?
      send_notification(result[:message], user_id, :success) if user_id.present?
    elsif user_id.present?
      send_notification(result[:errors], user_id, :danger)
    end
  end

  def send_documents_for_esign(folder_id, user_id)
    parent_folder = Folder.find(folder_id)
    folder_ids = parent_folder.descendant_ids << folder_id
    documents = Document.where(folder_id: folder_ids)

    # Get all the generated documents
    documents = documents.not_template.not_sent_for_esign.generated.approved
    # Dont include the Cancelled or completed ones
    documents = documents.where.not(esign_status: Document::SKIP_ESIGN_UPDATE_STATUSES)

    Rails.logger.debug { "Found #{documents.count} documents to esign" }
    documents.each do |doc|
      # Schedule each doc for esigning
      EsignJob.set(wait: rand(documents.count * 15).seconds).perform_later(doc.id, user_id)
    end

    if documents.blank?
      send_notification("No documents found for eSigning", user_id, :warning)
    else
      send_notification("Completed. #{documents.count} documents enqueued for eSigning", user_id, :info)
    end
  end
end
