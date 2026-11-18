# The toast shown when a background job has generated a document for the user (DocGenJob).
#
# It replaces the old "Document X generated for Y. Please refresh the page." text: the toast names
# the document as a link, and - when the page the user is on lists that owner's documents - the
# documents/_generated_alert partial's generated-document Stimulus controller fetches the new row
# (DocumentsController#list_row, rendered as the viewing user) and puts it at the top of that list,
# taking off the rows of any same-named documents the generation replaced.
#
# The row itself is not rendered here: _document needs current_user and Pundit, which a job has
# not got, so the browser asks for it.
class DocumentGeneratedAlert
  # document              - the Document just generated
  # user_id               - who gets the toast (the user_alert_<id> stream, as UserAlert)
  # replaced_document_ids - ids of documents the generation destroyed, whose rows should go
  # position              - nth document of a batch run, shown when > 1
  def self.broadcast(document, user_id:, replaced_document_ids: [], position: nil)
    return if document.blank? || user_id.blank?

    Turbo::StreamsChannel.broadcast_replace_to(
      "user_alert_#{user_id}",
      target: "user_alert",
      partial: "documents/generated_alert",
      locals: { document:, replaced_document_ids: Array(replaced_document_ids), position: }
    )
  end
end
