# frozen_string_literal: true

# Which documents an assistant lookup may name, open or analyse: the user's Pundit scope for Document is only
# "this firm" (BaseScope), so each document is also checked with DocumentPolicy#show? — private folders, owner
# visibility and import archives — exactly as the Documents screen and McpRecordLookup.find do.
#
# Security review 2026-12-15, finding H1 (docs/modules/ai/support_assistant_security_review.md): get_document and
# list_documents returned a signed file URL for documents the user may not open. Now every lookup first checks
# DocumentPolicy#show? (document_visible?), so the in-app view_link is only given for a document the user may open
# (it checks access again when opened). The signed file_url / download_file_url still come back from the tools over
# /mcp, where an external client needs them; the Support Assistant's bridge (McpToolBridge::SIGNED_URL_KEYS) strips
# them, so an answer can only point at the in-app view_link.
module AssistantDocumentAccess
  # How many name matches are checked for one the user may open, when a document is looked up by name
  NAME_CANDIDATES = 20

  private

  # H1 — may this user open this document?
  def document_visible?(document)
    document && Pundit.policy(@user, document).show?
  end

  # H1 — one document by id or name, only if the user may open it; a hidden one reads as not found
  def visible_document(scope, document_id: nil, name: nil)
    if document_id.present?
      document = scope.find_by(id: document_id)
      return document if document_visible?(document)

      return nil
    end
    return if name.blank?

    # Exact name first, then a part of the name, skipping any the user may not open
    exact = scope.where(name: name).limit(NAME_CANDIDATES).to_a
    partial = scope.where("name LIKE ?", "%#{ActiveRecord::Base.sanitize_sql_like(name)}%").limit(NAME_CANDIDATES).to_a
    (exact + partial).uniq.find { |document| document_visible?(document) }
  end

  # @return [String] "20 or more" when no more names than that were checked
  def matches_in_words(documents) = documents.size >= NAME_CANDIDATES ? "At least #{NAME_CANDIDATES}" : documents.size.to_s

  # Every document a name fits, of those the user may open: the ones with exactly this name, or else those with it in their name. Files kept on an
  # assistant are instructions written for an AI, and are never offered by name
  # @return [Array<Document>] at most NAME_CANDIDATES
  def visible_documents_named(scope, name)
    return [] if name.blank?

    scope = scope.where("documents.owner_type IS NULL OR documents.owner_type <> 'SupportAgent'").order(created_at: :desc, id: :desc).limit(NAME_CANDIDATES)
    exact = visible_documents(scope.where(name: name))
    exact.presence || visible_documents(scope.where("documents.name LIKE ?", "%#{ActiveRecord::Base.sanitize_sql_like(name)}%"))
  end

  # H1 — a bounded list (already limited by the caller), without the documents the user may not open
  def visible_documents(documents)
    documents.to_a.select { |document| document_visible?(document) }
  end
end
