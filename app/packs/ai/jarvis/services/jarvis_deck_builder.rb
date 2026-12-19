# frozen_string_literal: true

# Turns the answers Jarvis showed (the whole sitting, or the ones named; at most JarvisDeck::MAX_SLIDES) in this sitting into an IC deck (add-jarvis-wow D67, card ⑦). Each slide is the DATA the
# Phase 1 builders drew (JarvisAnswerTable / JarvisPivot, JarvisAnswerChart, JarvisKpiTiles), re-run on the same result-cache entry
# with the same arguments, so layout rules, caps, money format and the header ("Capital remittances · Fund II · … · 17 Dec 2026
# 09:11", from JarvisFilterLabel) are the ones the panel used. Nothing is typed by the model and nothing is queried: the cache is
# the only source, so a figure on a slide is the figure Jarvis drew (E421).
#
# A table slide keeps its first ROWS_PER_SLIDE rows ("first 12 of 31"). A slide whose lookup has left the cache is left out and
# named to the model (E419); no usable answer at all is a refusal in words for the model (X405). The builder never touches
# a business table beyond the fund's name for the default title (read as the user, McpRecordLookup).
#
# @see openspec/changes/add-jarvis-wow/design.md (D67), lld.md (Method Contracts)
module JarvisDeckBuilder
  NONE_YET = "I make slides only from answers in this sitting — ask me the questions first."
  SHOWS = %w[table chart tiles].freeze

  module_function

  # @param session [JarvisSession]
  # @param slides [Array<Hash>] { "call_ref", "show" => table|chart|tiles, "args" => the arguments of show_table/show_chart/show_kpis }
  # @param caption [String, nil] the deck's title (at most 80 characters); a default names the fund and the date
  # @return [Hash] { deck:, notes: } or { refusal: } in words for the model
  def call(session:, slides:, caption: nil)
    specs = Array(slides).grep(Hash).map(&:stringify_keys)
    # No picks: the whole sitting, every table, chart and set of tiles in the order it was drawn (owner, Dec 19, 2026: the deck held
    # only the last chart because Gemini named only that one)
    specs = JarvisDrawnScreens.in_order(session) if specs.empty?
    return { refusal: NONE_YET } if specs.empty?

    notes = []
    notes << "#{JarvisDeck::MAX_SLIDES} slides at most; the first #{JarvisDeck::MAX_SLIDES} are built" if specs.size > JarvisDeck::MAX_SLIDES
    built = specs.first(JarvisDeck::MAX_SLIDES).filter_map { |spec| slide_for(session, spec, notes) }
    return { refusal: [NONE_YET, *notes].join(" ") } if built.empty?

    deck = JarvisDeck.new(entity_id: session.entity_id, user_id: session.user_id, jarvis_session_id: session.id,
                          title: title_for(session, caption, specs), slides: built)
    return { refusal: deck.errors.full_messages.to_sentence } unless deck.save

    { deck: deck, notes: notes }
  end

  # @return [Hash, nil] the slide as stored (string keys, JSON-safe), nil when it cannot be drawn (the reason is added to notes)
  def slide_for(session, spec, notes)
    call_ref = spec["call_ref"].to_s
    show = spec["show"].to_s
    args = spec["args"].is_a?(Hash) ? spec["args"].stringify_keys : {}
    # A slide may name the screen (the show_table / show_chart / show_kpis call) rather than its lookup: use what that screen drew from
    if (drawn_screen = JarvisDrawnScreens.screen(session, call_ref))
      call_ref = drawn_screen["call_ref"].to_s
      show = drawn_screen["show"] # the screen is what it was: a chart stays a chart whatever the slide says
      args = drawn_screen["args"] if bare?(show, args)
    end
    return skip(notes, call_ref, "show must be table, chart or tiles") unless SHOWS.include?(show)

    # The model often sends no arguments ("these last few"): copy the ones the screen was drawn with (owner, 2026-12-19)
    args = JarvisDrawnScreens.args_for(session, call_ref, show) || args if bare?(show, args)
    # A tiles slide names its lookups in its items; the others name theirs in call_ref
    entry_refs = show == "tiles" ? Array(args["items"]).grep(Hash).map { |item| item.stringify_keys["call_ref"].to_s } : [call_ref]
    held = entry_refs.map { |ref| [ref, JarvisResultCache.read(session, ref)] }
    gone = held.select { |_ref, entry| entry.nil? }.map(&:first)
    return skip(notes, gone.first.presence || call_ref, "is no longer held — left out") if gone.any? || entry_refs.empty?

    drawn = draw(session, show, call_ref, args)
    return skip(notes, call_ref, drawn[:refusal] || "could not be drawn — left out") unless drawn[:snapshot]

    snapshot = JSON.parse(drawn[:snapshot].to_json)
    entry = held.first.last
    locals = fit_rows(snapshot["kind"], snapshot["locals"])
    # The deck gives each slide its own title (editable); the model's small title is only the default
    # (the partials still expect a `title` local, so it is emptied, not removed)
    title = (locals["title"].presence || default_slide_title(show, entry, locals)).to_s.squish.truncate(JarvisDeck::TITLE_MAX)
    locals = locals.merge("title" => nil) if locals.key?("title")
    { "kind" => snapshot["kind"], "locals" => locals, "title" => title, "call_ref" => call_ref, "source_tool" => entry["tool"],
      "built_at" => entry["fetched_at"] }
  end

  # Arguments that cannot draw anything on their own: no columns for a table, no x or y for a chart, no items for tiles
  def bare?(show, args)
    case show
    when "table" then Array(args["columns"]).empty? && !args["pivot"].is_a?(Hash)
    when "chart" then args["x"].blank? || Array(args["y"]).empty?
    when "tiles" then Array(args["items"]).empty?
    else false
    end
  end

  def draw(session, show, call_ref, args)
    case show
    when "table"
      table = JarvisAnswerTable.render(session: session, call_ref: call_ref, columns: args["columns"], title: args["title"], pivot: args["pivot"].is_a?(Hash) ? args["pivot"] : nil)
      table.to_h.slice(:snapshot, :refusal).presence || { refusal: "no table to draw" }
    when "chart"
      chart = JarvisAnswerChart.render(session: session, call_ref: call_ref, x: args["x"], y: args["y"], series: args["series"], kind: args["kind"],
                                       title: args["title"], turn_seq: 0, currency: args["currency"])
      chart.to_h.slice(:snapshot, :refusal)
    else
      tiles = JarvisKpiTiles.render(session: session, items: args["items"])
      tiles[:html] ? { snapshot: tiles[:snapshot] } : { refusal: tiles[:notes].join("; ") }
    end
  end

  # D67 — a table or comparison shows its first ROWS_PER_SLIDE rows; the rest are counted in "and N more" and the header says so.
  # The total row (if any) stays: it is the figure the panel showed and says how many rows it covers.
  def fit_rows(kind, locals)
    key = { "table" => "rows", "pivot" => "body" }[kind]
    rows = key && locals[key]
    return locals if rows.nil? || rows.size <= JarvisDeck::ROWS_PER_SLIDE

    total = rows.size + locals["more"].to_i
    locals.merge(key => rows.first(JarvisDeck::ROWS_PER_SLIDE), "more" => total - JarvisDeck::ROWS_PER_SLIDE,
                 "header" => "#{locals['header']} · first #{JarvisDeck::ROWS_PER_SLIDE} of #{total}")
  end

  def default_slide_title(show, entry, locals)
    case show
    when "chart" then locals["heading"]
    when "tiles" then "Headline figures"
    else locals["header"].to_s.split(" · ").first.presence || entry["tool"].to_s.humanize
    end
  end

  def skip(notes, call_ref, reason)
    notes << "#{call_ref} #{reason}"
    nil
  end

  # "Fund II IC notes · 18/12/2026": the caption when Jarvis was given one, else the fund of the first lookup (read as the user),
  # else the firm
  def title_for(session, caption, specs)
    return caption.to_s.squish.truncate(JarvisDeck::TITLE_MAX) if caption.to_s.squish.present?

    subject = fund_name(session, specs) || session.entity.name
    "#{subject} IC notes · #{I18n.l(Date.current)}".truncate(JarvisDeck::TITLE_MAX)
  end

  def fund_name(session, specs)
    ref = specs.filter_map { |spec| spec["call_ref"].presence }.first
    entry = ref && JarvisResultCache.read(session, ref)
    args = entry && entry["args"].to_h.stringify_keys
    id = args && (Array(args["fund_ids"]).first || args["query"].to_h["fund_id_eq"])
    return nil unless id

    record, _error = McpRecordLookup.find(session.user, "Fund", id)
    record.try(:name)
  end
end
