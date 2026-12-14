# Runs the Template Check on a template's stored file for "Check now" and replaces the card on every page
# showing it (openspec/changes/add-sablon-template-check, card ⑤). Worked examples H4, E30, X7.
class TemplateCheckJob < ApplicationJob
  queue_as :default
  sidekiq_options retry: 3

  def perform(document_id, user_id)
    document = Document.find_by(id: document_id)
    user = User.find_by(id: user_id)
    return unless document && user

    # X7 — the user may have lost edit rights since clicking: nothing is stored
    return unless Pundit.policy(user, document).check_template?

    TemplateCheck.check_and_record!(document, source: "check_now", user:)
    broadcast(document)
  end

  private

  # H4 — the card updates without a page reload
  def broadcast(document)
    Turbo::StreamsChannel.broadcast_replace_to(
      [document, :template_check],
      target: ActionView::RecordIdentifier.dom_id(document, :template_check),
      partial: "documents/template_check",
      locals: { document:, checking: false }
    )
  end
end
