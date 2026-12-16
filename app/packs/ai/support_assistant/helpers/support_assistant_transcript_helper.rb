# frozen_string_literal: true

# H47 — the Support Assistant conversation PDF (support_assistant_transcripts/show): each answer as the window
# draws it, ready for paper.
module SupportAssistantTranscriptHelper
  # An answer's markdown in the window's layout (AiChatHelper#ai_answer_html: the same sanitising, Summary card,
  # Key figures, tables, charts), with what only a screen needs changed for print: no Ask buttons, and every
  # folded part ("Where this comes from") open, since a PDF cannot be clicked open.
  #
  # @param item [AiChatItem] an answer
  # @return [ActiveSupport::SafeBuffer]
  def transcript_answer_html(item)
    fragment = Nokogiri::HTML5.fragment(ai_answer_html(item.text, mode: :rich, ask_buttons: false, record_names: item.record_names, unwrap_outside_links: true).to_s)
    fragment.css("details").each { |details| details["open"] = "open" }
    # Only an attribute was added to markup ai_answer_html has already sanitised
    fragment.to_html.html_safe # rubocop:disable Rails/OutputSafety
  end

  # How long an answer took, from its question: "answered in 48 seconds"
  #
  # @param question [AiChatItem, nil]
  # @param answer [AiChatItem]
  # @return [String, nil]
  def transcript_answer_time(question, answer)
    return nil unless question && answer.status == :answered

    seconds = (answer.time - question.time).round
    # An answer's time is when it last changed: one changed much later (rated, re-run) says nothing of the wait
    return nil unless seconds.positive? && seconds <= 1.hour

    # Exact seconds up to a minute and a half, then whole minutes
    "answered in #{seconds < 90 ? pluralize(seconds, 'second') : pluralize((seconds / 60.0).round, 'minute')}"
  end

  # chart.js's own bundle (the importmap's "chart.js" pin, self-contained ESM), for a <script type="text/plain">
  # the page imports from a blob URL. Embedded, not fetched: the print page has no origin of its own, so a module
  # fetched from our host would need CORS headers, and headless Chrome then fetches nothing at all.
  #
  # @return [ActiveSupport::SafeBuffer]
  def transcript_chartjs_source
    # Our own vendored file, checked to hold no closing script tag (SupportAssistantTranscriptPdf.chartjs_source)
    SupportAssistantTranscriptPdf.chartjs_source.html_safe # rubocop:disable Rails/OutputSafety
  end

  # The page the conversation's first question was asked from, when the user left it on (H35)
  #
  # @param messages [Array<AgentChatMessage>]
  # @return [String, nil]
  def transcript_page_label(messages)
    ref = messages.find { |message| message.role == "user" }&.metadata.to_h["page_ref"].to_h
    ref["label"].presence if ref["included"] != false
  end
end
