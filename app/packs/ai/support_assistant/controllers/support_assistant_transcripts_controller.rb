# frozen_string_literal: true

# One Support Assistant conversation, read-only, at its own address — the link the window's Copy link button
# gives (H48) — or as a PDF (H47). Every question and answer as the window shows them, with how each answer
# was worked out and the version line.
#
# Who may open it is AgentChatSessionPolicy#show?: its own user, or a colleague in the same firm who can open
# every record it links to (X75, X76); never a deleted one (E60).
#
# @see SupportAssistantTranscriptPdf (headless Chrome, as the fund dashboard PDF)
# @see openspec/changes/add-support-assistant/business-rules.md (H47, H48, X75, X76, E60)
class SupportAssistantTranscriptsController < ApplicationController
  # @route GET /support_agents/:support_agent_id/chats/:id/transcript(.pdf)
  def show
    @support_agent = SupportAgent.find(params[:support_agent_id])
    @session = AgentChatSession.find_by!(id: params[:id], support_agent: @support_agent)
    authorize @session
    @messages = @session.agent_chat_messages.order(:created_at, :id).to_a
    @title = SupportAssistantTranscriptPdf.title(@messages)

    respond_to do |format|
      format.html do
        @bread_crumbs = { "Support Assistant" => nil, @title.truncate(60) => nil }
      end
      format.pdf { send_pdf }
    end
  end

  private

  def send_pdf
    html = render_to_string(template: "support_assistant_transcripts/print", layout: false, formats: [:html])
    # Assets load from our own host only (WithTrustedPdfHost, H4)
    pdf = SupportAssistantTranscriptPdf.render(html:, host: "#{request.protocol}#{trusted_pdf_host}/", protocol: request.protocol, title: @title)
    send_data pdf, type: "application/pdf", disposition: :attachment, filename: SupportAssistantTranscriptPdf.filename(@title, @session)
  end
end
