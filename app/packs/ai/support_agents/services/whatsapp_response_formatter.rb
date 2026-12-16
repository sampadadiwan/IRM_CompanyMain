# frozen_string_literal: true

# Converts HTML/Markdown agent responses into WhatsApp-friendly plain text.
#
# WhatsApp supports a limited subset of formatting:
#   *bold* for bold text
#   _italic_ for italic text
#   ~strikethrough~
#   ```code```
#
# HTML tags and chart rendering blocks are stripped; HTML and Markdown tables become one card
# per row (see #render_card); "- " / "* " list items become "• " bullets (W9). An answer longer than
# WATI's 4,096-character session message limit is not cut: .split breaks it into several messages
# between paragraphs (W16).
#
class WhatsappResponseFormatter
  WATI_MAX_LENGTH = 4096

  # A Markdown table's separator row: "---|---", "|:--|--:|" or a one-column "|---|"
  TABLE_SEPARATOR = /\A\s*\|?\s*:?-+:?\s*(\|\s*:?-+:?\s*)+\|?\s*\z|\A\s*\|\s*:?-+:?\s*\|\s*\z/

  # Marks where a rendered table goes back in; see #render_table
  TABLE_PLACEHOLDER = /\u0000(\d+)\u0000/

  # @param text [String] raw HTML or Markdown from the LLM
  # @return [String] WhatsApp-compatible plain text
  # @param unwrap_outside_links [Boolean] OB-8 — Support Assistant only: a link outside the app (not an app path, not on
  #   SupportAssistantAnswerFilter's allow-list) is sent as text WhatsApp does not turn into a tappable link, the same
  #   rule the web window applies (AiChatHelper#unwrap_outside_link_nodes, via SupportAssistantAnswerFilter.outside_link?)
  def self.format(text, unwrap_outside_links: false)
    new(text, unwrap_outside_links:).format
  end

  # W16 — the formatted text as WhatsApp messages of at most WATI_MAX_LENGTH characters, split at
  # paragraph breaks, then line breaks, and only as a last resort inside a line
  #
  # @param text [String] formatted text
  # @return [Array<String>] the messages, in order (none for blank text)
  def self.split(text, limit: WATI_MAX_LENGTH)
    parts = []
    current = +""
    text.to_s.strip.split(/\n{2,}/).each do |paragraph|
      pieces = paragraph.length <= limit ? [paragraph] : split_long(paragraph, limit)
      pieces.each do |piece|
        joined = current.empty? ? piece : "#{current}\n\n#{piece}"
        if joined.length <= limit
          current = joined
        else
          parts << current unless current.empty?
          current = piece.dup
        end
      end
    end
    parts << current unless current.empty?
    parts
  end

  # A paragraph over the limit: by lines, and a line over the limit in fixed slices
  def self.split_long(paragraph, limit)
    paragraph.split("\n").flat_map { |line| line.length <= limit ? [line] : line.scan(/.{1,#{limit}}/m) }
             .each_with_object([]) do |line, chunks|
      if chunks.any? && (chunks.last.length + 1 + line.length) <= limit
        chunks[-1] = "#{chunks.last}\n#{line}"
      else
        chunks << line.dup
      end
    end
  end
  private_class_method :split_long

  def initialize(text, unwrap_outside_links: false)
    @text = text.to_s
    @unwrap_outside_links = unwrap_outside_links
    @tables = []
  end

  def format
    result = @text.dup

    result = strip_chart_blocks(result)
    result = convert_html_tables(result)
    result = strip_html_tags(result)
    result = convert_markdown_tables(result)
    result = outside_code_blocks(result) do |part|
      part = defang_bare_outside_links(part) if @unwrap_outside_links
      squeeze_spaces(convert_bullets(convert_headers(convert_bold(convert_markdown_links(part)))))
    end
    result = result.gsub(TABLE_PLACEHOLDER) { @tables[::Regexp.last_match(1).to_i] }
    normalize_whitespace(result)
  end

  private

  # Remove chart rendering divs — not renderable on WhatsApp
  def strip_chart_blocks(text)
    text
      .gsub(%r{<div[^>]*data-controller="chart-renderer"[^>]*>.*?</div>}m, "📊 Chart available on the web portal")
      .gsub(%r{<canvas[^>]*data-chart-renderer-target[^>]*>.*?</canvas>}m, "")
  end

  # Convert simple HTML tables to cards (see #render_table); the first row is the header
  def convert_html_tables(text)
    text.gsub(%r{<table[^>]*>(.*?)</table>}mi) do |_table_match|
      table_content = ::Regexp.last_match(1)
      rows = table_content.scan(%r{<tr[^>]*>(.*?)</tr>}mi).map(&:first).map do |row|
        row.scan(%r{<t[dh][^>]*>(.*?)</t[dh]>}mi).map { |c| strip_html_tags(c.first).strip }
      end
      "\n#{render_table(rows.first || [], rows.drop(1))}\n"
    end
  end

  # Strip all remaining HTML tags
  def strip_html_tags(text)
    text
      .gsub(%r{<br\s*/?>}, "\n")
      .gsub(%r{</?(p|div|section|article|header|footer|main|li|ul|ol)[^>]*>}, "\n")
      .gsub(/<[^>]+>/, "")
      .gsub('&amp;', "&")
      .gsub('&lt;', "<")
      .gsub('&gt;', ">")
      .gsub('&nbsp;', " ")
      .gsub('&quot;', '"')
      .gsub('&#39;', "'")
  end

  # Convert Markdown pipe tables, with or without the outer pipes, to cards
  # (see #render_table). A table is a line with a pipe followed by a separator row such as
  # "---|---" or "|:--|--:|"; the separator must contain a pipe so a "---" rule is left alone.
  def convert_markdown_tables(text)
    lines = text.split("\n", -1)
    out = []
    i = 0
    while i < lines.size
      if lines[i].include?("|") && lines[i + 1].to_s.match?(TABLE_SEPARATOR)
        header = split_table_row(lines[i])
        i += 2
        rows = []
        while i < lines.size && lines[i].include?("|")
          rows << split_table_row(lines[i])
          i += 1
        end
        out.push("", render_table(header, rows), "")
      else
        out << lines[i]
        i += 1
      end
    end
    out.join("\n")
  end

  def split_table_row(line)
    line.strip.delete_prefix("|").delete_suffix("|").split("|", -1).map(&:strip)
  end

  # Renders a table as cards and returns a placeholder for it. The cards are put back after the
  # heading, bold and whitespace passes, which would otherwise rework them: a "# of LPs: 12" line
  # would become a heading. Their cells get the link and bold conversion here instead.
  def render_table(header, rows)
    @tables << (rows.empty? ? header.join(" | ") : rows.map { |cells| render_card(header, cells) }.join("\n\n"))
    "\u0000#{@tables.size - 1}\u0000"
  end

  # WhatsApp has no tables, and padded columns wrap on a phone, so each row becomes a card:
  # the first column in bold as its title, then "Header: value" for the other non-empty cells.
  #
  #   *Fund 1 (INR)*
  #   IRR (XIRR): 21.06%
  #   As of: 29 May 2026
  def render_card(header, cells)
    title, *values = cells
    title = plain_cell(title)
    lines = title.empty? ? [] : ["*#{title}*"]
    values.each_with_index do |value, idx|
      next if value.blank?

      label = plain_cell(header[idx + 1])
      # OB-8 — a table's cells are put back after the text passes, so a bare outside address in a cell is defanged here
      value = convert_bold(convert_markdown_links(@unwrap_outside_links ? defang_bare_outside_links(value.strip) : value.strip))
      lines << (label.empty? ? value : "#{label}: #{value}")
    end
    lines.join("\n")
  end

  # A cell's text without emphasis markers, for titles and labels that are bolded or plain
  def plain_cell(cell)
    convert_markdown_links(cell.to_s).gsub(/\*\*|__|\*|`/, "").strip
  end

  # Convert [text](url) Markdown links to "text: url"
  def convert_markdown_links(text)
    text.gsub(/\[([^\]]+)\]\(([^)]+)\)/) do
      label = ::Regexp.last_match(1)
      url = ::Regexp.last_match(2)
      "#{label}: #{@unwrap_outside_links ? defang_if_outside(url) : url}"
    end
  end

  # OB-8 — WhatsApp makes any http(s) address or bare domain tappable. An outside address stays readable (a copied one carries the invisible characters)
  # but gets a zero-width space after the scheme and after each dot of its host, which stops WhatsApp linking it.
  def defang_if_outside(url)
    # Already defanged (the bare pass runs before the Markdown pass and sees a link's target too)
    # Only a web address is defanged: a mailto:/tel: or app-path target stays exactly as it is
    return url unless url.match?(%r{\A(?:https?:)?//|\Awww\.}i)
    return url if url.include?("\u200B") || !SupportAssistantAnswerFilter.outside_link?(url, whatsapp_link_hosts)

    url.sub(%r{\A((?:https?:)?//)?([^/?#\s]*)}i) { "#{::Regexp.last_match(1)}\u200B#{::Regexp.last_match(2).gsub('.', ".\u200B")}" }
  end

  # OB-8 — a bare outside address in the text (the answer filter leaves one after turning a link into "label (url)")
  def defang_bare_outside_links(text)
    text.gsub(SupportAssistantAnswerFilter::BARE_WEB_LINK) { |url| defang_if_outside(url) }
  end

  # No request on a WhatsApp turn: the allow-list and the app's own host
  def whatsapp_link_hosts
    SupportAssistantAnswerFilter::OUTSIDE_LINK_HOSTS +
      [Rails.application.routes.default_url_options[:host], ENV.fetch("HOST", nil)].compact_blank
  end

  # Convert **bold** and __bold__ to *bold* (WhatsApp bold)
  def convert_bold(text)
    text
      .gsub(/\*\*(.+?)\*\*/, '*\1*')
      .gsub(/__(.+?)__/, '*\1*')
  end

  # W9 — "- item" / "* item" list lines become "• item"; a nested item becomes "◦ item" behind an em
  # space per level (em spaces survive #squeeze_spaces, which runs next). WhatsApp shows "- " literally,
  # and a "* " line start reads like a stray bold marker. A "---" rule is not a list item (no space
  # after the first dash), and neither is a "*bold*" line start.
  def convert_bullets(text)
    text.gsub(/^([ \t]*)[-*+][ \t]+(?=\S)/) do
      depth = ::Regexp.last_match(1).length / 2
      depth.zero? ? "• " : "#{"\u2003" * depth}◦ "
    end
  end

  # Convert Markdown headers (## Heading) to *Heading* (WhatsApp bold line)
  def convert_headers(text)
    text.gsub(/^\#{1,6}\s+(.+)$/) { "*#{::Regexp.last_match(1)}*" }
  end

  # Applies the block to the text outside ``` blocks only, so a rendered table's column padding
  # and cells (a "# of LPs" header, say) reach WhatsApp untouched.
  def outside_code_blocks(text)
    text.split(/(```.*?```)/m).map { |part| part.start_with?("```") ? part : yield(part) }.join
  end

  def squeeze_spaces(text)
    text.gsub(/[ \t]+/, " ")
  end

  # Collapse excessive blank lines but preserve paragraph breaks
  def normalize_whitespace(text)
    text.gsub(/\n{3,}/, "\n\n").strip
  end
end
