# render.rb <walkthrough.md>: writes the same walkthrough as one HTML page beside it. Run with `bundle exec ruby`.
# The page needs nothing else: no internet, no other files. It opens from disk and prints. Light, with a button for dark.
#
# It reads the headings and labels of template.md:
#   # title · the line below it · > the warning · ## parts · ### stops · #### loans
#   **Open:** address        -> a button       **What you see** / **Why it is there:** / **Try this:** / **What happens next:**
#   a ```flow block          -> a row of steps (one a line; "late: …" is the side branch)
require "redcarpet"
require "nokogiri"
require "cgi"

class WalkthroughPage
  LABELS = { "Why it is there" => "why", "Try this" => "try", "What happens next" => "next" }.freeze
  # Words that are a loan's state in a table cell => tint
  STATES = { "In default" => "bad", "Watch" => "warn", "Restructured" => "info", "Waiting for approval" => "info", "Active" => "good", "Closed" => "mute", "Draft" => "mute" }.freeze

  # Always opens light, whatever the computer is set to. The choice is kept for next time where the browser allows it, and
  # paper is always light. Without scripts the page is light and the button stays hidden
  SCRIPT = <<~JS.freeze
    (() => {
      const root = document.documentElement, button = document.querySelector(".theme");
      const show = (theme) => { root.dataset.theme = theme; button.textContent = theme === "dark" ? "Light theme" : "Dark theme"; };
      let kept = null, before = null;
      try { kept = localStorage.getItem("walkthrough-theme"); } catch (e) { /* private window */ }
      show(kept === "dark" ? "dark" : "light");
      button.hidden = false;
      button.addEventListener("click", () => {
        show(root.dataset.theme === "dark" ? "light" : "dark");
        try { localStorage.setItem("walkthrough-theme", root.dataset.theme); } catch (e) { /* private window */ }
      });
      addEventListener("beforeprint", () => { before = root.dataset.theme; show("light"); });
      addEventListener("afterprint", () => show(before));
    })();
  JS

  CSS = <<~CSS.freeze
    :root{color-scheme:light;--bg:#f5f7fb;--card:#fff;--ink:#2a3547;--soft:#5a6a85;--line:#e3e8f0;--accent:#3f63d6;--tint:#ecf2ff;--good:#0b7a63;--goodbg:#e0f7f1;--warn:#8a5a00;--warnbg:#fef3dc;--bad:#b3372b;--badbg:#fdeae7}
    :root[data-theme=dark]{color-scheme:dark;--bg:#151a24;--card:#1e2533;--ink:#e6ebf5;--soft:#a5b1c7;--line:#323c50;--accent:#8facff;--tint:#26314a;--good:#6fdcc0;--goodbg:#173a34;--warn:#f3c66b;--warnbg:#40341a;--bad:#ff9d91;--badbg:#472420}
    .theme{font:inherit;font-size:14px;margin:0 0 14px 10px;padding:5px 12px;border:1px solid var(--line);border-radius:8px;background:var(--card);color:var(--ink);cursor:pointer}
    *{box-sizing:border-box}html{scroll-behavior:smooth;scroll-padding-top:20px}
    body{margin:0;background:var(--bg);color:var(--ink);font:16px/1.6 system-ui,-apple-system,"Segoe UI",Roboto,sans-serif;display:grid;grid-template-columns:250px minmax(0,860px);gap:40px;justify-content:center;padding:32px 24px 80px}
    nav{position:sticky;top:32px;align-self:start;max-height:calc(100vh - 64px);overflow:auto;font-size:14px}nav ul{list-style:none;margin:0;padding:0}
    nav a{display:block;padding:4px 10px;border-radius:6px;color:var(--soft);text-decoration:none}nav a:hover,nav a:focus-visible{background:var(--tint);color:var(--accent)}nav .h2 a{color:var(--ink);font-weight:600;margin-top:10px}nav .h3 a{padding-left:20px}nav .h4 a{padding-left:36px}
    h1{font-size:30px;line-height:1.25;margin:0 0 6px;text-wrap:balance}h2{font-size:22px;margin:44px 0 14px}h3{font-size:19px;margin:0;display:flex;align-items:center;gap:10px}h4{font-size:17px;margin:0 0 4px}h4 span{color:var(--soft);font-weight:400;margin-left:8px}
    a{color:var(--accent)}p{margin:10px 0}.meta,.question,.address{color:var(--soft)}.meta{margin:0}.question{margin:2px 0 12px}
    .warning{background:var(--warnbg);color:var(--warn);padding:10px 14px;border-radius:8px}
    .card{background:var(--card);border:1px solid var(--line);border-radius:12px;padding:24px;margin:18px 0}.loan{border-top:1px solid var(--line);padding-top:20px;margin-top:24px}
    .step{display:inline-grid;place-items:center;width:30px;height:30px;border-radius:50%;background:var(--tint);color:var(--accent);font-size:15px;flex:none}
    .open{display:flex;flex-wrap:wrap;align-items:center;gap:6px 14px}.address{font-size:13px;overflow-wrap:anywhere}
    .button{background:var(--accent);color:var(--card);padding:7px 16px;border-radius:8px;text-decoration:none;font-weight:600;font-size:14px}.button:hover{filter:brightness(1.08)}:focus-visible{outline:2px solid var(--accent);outline-offset:2px}
    .see{margin-bottom:4px}.note{border-radius:8px;padding:12px 14px;margin:14px 0}.note strong{display:block;font-size:14px}.why{background:var(--tint)}.try{background:var(--goodbg)}.next{border:1px solid var(--line)}.try strong{color:var(--good)}.why strong{color:var(--accent)}
    .scroll{overflow-x:auto;margin:12px 0}table{border-collapse:collapse;width:100%;font-size:15px;font-variant-numeric:tabular-nums}th{text-align:left;color:var(--soft);font-weight:600;font-size:14px}th,td{padding:9px 14px 9px 0;border-bottom:1px solid var(--line);vertical-align:top}tr:last-child td{border-bottom:0}
    main>.scroll{background:var(--card);border:1px solid var(--line);border-radius:12px;padding:8px 20px}.facts td:first-child{color:var(--soft);width:42%}
    .state{display:inline-block;padding:1px 9px;border-radius:6px;font-size:14px;white-space:nowrap;background:var(--tint);color:var(--accent)}.good{background:var(--goodbg);color:var(--good)}.warn{background:var(--warnbg);color:var(--warn)}.bad{background:var(--badbg);color:var(--bad)}.mute{background:var(--bg);color:var(--soft)}
    .flow{list-style:none;display:flex;flex-wrap:wrap;gap:10px 30px;padding:0;margin:14px 0}.flow li{position:relative;background:var(--card);border:1px solid var(--line);border-radius:8px;padding:9px 14px;font-size:15px}.flow li:not(:last-child)::after{content:"\\2192";position:absolute;right:-23px;color:var(--soft)}.late{color:var(--soft)}
    @media(max-width:900px){body{display:block;padding:20px 16px 60px}nav{position:static;max-height:none;margin-bottom:28px}nav .h4{display:none}.card{padding:18px 16px}.flow{padding-right:26px}}
    @media print{body{display:block;background:#fff;padding:0;font-size:12px}nav{display:none}.card{break-inside:auto;border:0;padding:0}h3,h4,.open{break-after:avoid}tr,.note{break-inside:avoid}}
  CSS

  def initialize(markdown)
    # Typed text can hold tags: they are shown, never run
    options = { escape_html: true, safe_links_only: true }
    @html = Redcarpet::Markdown.new(Redcarpet::Render::HTML.new(options), tables: true, fenced_code_blocks: true, autolink: true, no_intra_emphasis: true).render(markdown)
    @doc = Nokogiri::HTML5.fragment(@html)
  end

  def to_html
    title = take("h1") || "Debt fund walkthrough"
    meta = take("p")
    warning = @doc.at_css("blockquote")&.remove
    flows
    labels
    tables
    body = sections
    page(title, meta, warning&.text&.strip, body)
  end

  private

  def take(tag) = @doc.at_css(tag)&.remove&.text

  def flows
    @doc.css("pre").each do |pre|
      next unless pre.at_css("code")&.[]("class") == "flow"

      side, main = pre.text.strip.lines.map(&:strip).reject(&:empty?).partition { |line| line.start_with?("late:") }
      steps = main.map { |line| "<li>#{CGI.escapeHTML(line)}</li>" }.join
      late = side.map { |line| "<p class='late'>If a payment is late: #{CGI.escapeHTML(line.delete_prefix('late:').strip)}</p>" }.join
      pre.replace("<ol class='flow'>#{steps}</ol>#{late}")
    end
  end

  # A paragraph that starts with a known bold label
  def labels
    @doc.css("p").each do |p|
      strong = p.element_children.first
      next unless strong&.name == "strong" && p.text.strip.start_with?(strong.text)

      name = strong.text.delete_suffix(":")
      if name == "Open" && (link = p.at_css("a"))
        address = link["href"]
        p.replace("<p class='open'><a class='button' href='#{CGI.escapeHTML(address)}' target='_blank' rel='noopener'>Open this screen</a><span class='address'>#{CGI.escapeHTML(address)}</span></p>")
      elsif LABELS[name]
        p["class"] = "note #{LABELS[name]}"
        strong.content = name
        # The label becomes a line of its own, so what follows starts a sentence
        said = strong.next_sibling
        said.content = said.text.sub(/\A\s*([[:lower:]])/) { Regexp.last_match(1).upcase } if said&.text?
      elsif name == "What you see"
        p["class"] = "see"
      end
    end
    @doc.css("a:not(.button)").each { |a| a["target"] = "_blank" and a["rel"] = "noopener" }
  end

  def tables
    @doc.css("table").each do |table|
      # A table without column names is a list of facts
      head = table.at_css("thead")
      if head && head.text.strip.empty?
        head.remove
        table["class"] = "facts"
      end
      table.css("td").each do |cell|
        state, rest = cell.text.strip.split(", ", 2)
        # Alone, or with a count such as "Active, 33 days late". A sentence that happens to start with the word stays as it is
        next if rest && !rest.match?(/\A\d/)

        cell.inner_html = "<span class='state #{STATES[state]}'>#{state}</span>#{" #{CGI.escapeHTML(rest)}" if rest}" if STATES[state] && cell.element_children.empty?
      end
      table.wrap("<div class='scroll'></div>")
    end
  end

  # Each h3 becomes a card, each h4 a card inside it; h2 and h3 make the menu
  def sections
    @menu = []
    out = +""
    open_h4 = open_h3 = false
    @doc.children.each do |node|
      if %w[h2 h3 h4].include?(node.name)
        out << "</article>" if open_h4
        open_h4 = false
        if node.name != "h4"
          out << "</section>" if open_h3
          open_h3 = false
        end
        id = "s#{@menu.size + 1}"
        text = CGI.escapeHTML(node.text)
        @menu << [node.name, id, text]
        case node.name
        when "h2" then out << "<h2 id='#{id}'>#{text}</h2>"
        when "h3" then (out << "<section class='card' id='#{id}'>#{heading(node.text)}") and open_h3 = true
        else
          name, story = node.text.split(": ", 2)
          out << "<article class='loan' id='#{id}'><h4>#{CGI.escapeHTML(name)}#{"<span>#{CGI.escapeHTML(story)}</span>" if story}</h4>"
          open_h4 = true
        end
      else
        out << node.to_html
      end
    end
    out << "</article>" if open_h4
    out << "</section>" if open_h3
    out
  end

  # "1. Overview: what needs me today?" as a number, a name and the question it answers
  def heading(text)
    number, rest = text.match(/\A(\d+)\.\s+(.*)/m)&.captures
    name, question = (rest || text).split(": ", 2)
    "<h3>#{"<b class='step'>#{number}</b>" if number}#{CGI.escapeHTML(name)}</h3>#{"<p class='question'>#{CGI.escapeHTML(question.sub(/\A./, &:upcase))}</p>" if question}"
  end

  def page(title, meta, warning, body)
    menu = @menu.map { |tag, id, text| "<li class='#{tag}'><a href='##{id}'>#{tag == 'h2' ? text : text.split(': ').first}</a></li>" }.join
    <<~HTML
      <!DOCTYPE html>
      <html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><meta name="robots" content="noindex">
      <title>#{CGI.escapeHTML(title)}</title><style>#{CSS}</style></head>
      <body><nav aria-label="Contents"><button class="theme" type="button" hidden>Dark theme</button><ul>#{menu}</ul></nav>
      <main><header><h1>#{CGI.escapeHTML(title)}</h1><p class="meta">#{CGI.escapeHTML(meta.to_s)}</p>#{"<p class='warning'>#{CGI.escapeHTML(warning)}</p>" if warning}</header>
      #{body}</main><script>#{SCRIPT}</script></body></html>
    HTML
  end
end

if $PROGRAM_NAME == __FILE__
  source = ARGV.fetch(0) { abort "render.rb <walkthrough.md>" }
  text = File.read(source, encoding: "UTF-8")
  abort "Still has template notes or blanks: finish it first" if text.include?("<!--") || text.match?(/\{(base|id|Fund name|date|person|reader)\}/)
  target = source.sub(/\.md\z/, ".html")
  File.write(target, WalkthroughPage.new(text).to_html)
  puts "Saved #{target}"
end
