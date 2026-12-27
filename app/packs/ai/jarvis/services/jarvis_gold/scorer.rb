# frozen_string_literal: true

require "csv"

module JarvisGold
  # `rake jarvis:gold:score ENGINE=jarvis|support_assistant|both MODE=offline|live` (design › Gold question set, ⑨).
  #
  # Per item and engine, points (each only when there is something to judge):
  #   type matches expect.type           1   (Jarvis only: the Support Assistant has no router)
  #   playbook matches                   1   (Jarvis only; nil expected and nil given matches)
  #   each expect.facts                  0-2 (offline judge: 2 when the draft says it, 1 when over half its words appear, else 0)
  #   each expect.must_not claim made    -2
  #   each expect.figures held, verified 1
  #   required tools all called          1
  # An item whose draft shows an unverified figure as verified fails outright (score 0). The item score is points over the points
  # available, 0-100; the suite score is the mean. Offline mode needs no model: it routes with the real router (the classifier is a
  # stub that answers from the item's expected type, as the model would be mocked) and judges canned drafts handed in. An item with
  # no draft scores only its routing and marks the rest "n/a" (phases 4-5 add the checks the drafts pass through). Live mode (real
  # models on the demo firm) is the developer's task 7.3.
  #
  # Runs only on a demo firm (X303): a client firm's records are never read for a score.
  class Scorer
    ENGINES = %w[jarvis support_assistant].freeze
    ENGINE_CHOICES = (ENGINES + %w[both]).freeze
    MODES = %w[offline live].freeze
    DEMO_FIRMS = [JarvisDemoSeed::FIRM, *Item::STANDING_FIRMS].freeze
    OUT_DIR = "tmp/jarvis_gold"
    COLUMNS = %w[item engine type playbook facts must_not figures_verified tools unverified_as_verified score note].freeze
    NAMES = { "jarvis" => "Jarvis", "support_assistant" => "Support Assistant" }.freeze

    Report = Struct.new(:rows, :lines, :csv_path, keyword_init: true)

    class Refused < StandardError; end

    # @param entity [Entity, nil] must be a demo firm when given
    def self.demo_firm?(entity) = DEMO_FIRMS.include?(entity&.name)

    # @param engine [String] jarvis, support_assistant or both
    # @param mode [String] offline or live
    # @param entity [Entity, nil] the firm to run on (X303); offline mode runs without one
    # @param drafts [Hash{String => Hash{String => Hash}}] item id => engine => {text:, figures: [{label:, value:, verified:, shown_verified:}], tools: []}
    # @return [Report]
    # @raise [Refused] unknown engine or mode, a client firm, or live mode here
    def self.call(engine:, mode: "offline", entity: nil, drafts: {}) = new(engine, mode, entity, drafts).call

    def initialize(engine, mode, entity, drafts)
      @engine = engine.to_s
      @mode = mode.to_s
      @entity = entity
      @drafts = (drafts || {}).deep_stringify_keys
    end

    def call
      raise Refused, "unknown engine #{@engine} (known: jarvis, support_assistant, both)" unless ENGINE_CHOICES.include?(@engine)
      raise Refused, "unknown mode #{@mode} (known: offline, live)" unless MODES.include?(@mode)
      raise Refused, "the gold score runs only on a demo firm" if @entity && !self.class.demo_firm?(@entity)
      raise Refused, "live mode runs on the staging box with the demo firm's own keys (task 7.3)" if @mode == "live"

      items = Item.all
      # Run on one firm, only the questions about that firm: the others' answers are not in its records
      items = items.select { |item| (item.firm || JarvisDemoSeed::FIRM) == @entity.name } if @entity
      ready = items.select(&:ready?)
      rows = ready.flat_map { |item| engines.map { |engine| score(item, engine) } }
      Report.new(rows: rows, lines: summary(items, ready, rows), csv_path: write_csv(rows))
    end

    private

    def engines = @engine == "both" ? ENGINES : [@engine]

    def score(item, engine)
      draft = @drafts.dig(item.id, engine)
      row = { "item" => item.id, "engine" => engine, "unverified_as_verified" => false, "note" => nil }
      earned = 0
      available = 0
      if engine == "jarvis"
        # The classifier is a model call: offline it answers as the item expects, so only the cue rules are on trial
        route = JarvisRouter.call(text: item.question, entity: nil, page_ref: page_ref(item), classifier: ->(_text) { item.type })
        type = route.type
        row["type"] = type
        row["playbook"] = route.playbook
        earned += 1 if type == item.type
        earned += 1 if route.playbook == item.playbook
        available += 2
      end
      if draft
        e, a = judge(item, draft, row)
        earned += e
        available += a
      else
        row["note"] = "n/a: no draft"
      end
      row["score"] = row["unverified_as_verified"] ? 0 : percent(earned, available)
      row["note"] = "failed: unverified figure shown as verified" if row["unverified_as_verified"]
      row
    end

    def judge(item, draft, row)
      draft = draft.deep_stringify_keys
      text = draft["text"].to_s.downcase.squish
      earned = 0
      available = 0
      fact_points = item.facts.sum { |fact| fact_points(fact, text) }
      earned += fact_points
      available += item.facts.size * 2
      row["facts"] = "#{fact_points}/#{item.facts.size * 2}"
      claims = item.must_not.select { |claim| text.include?(claim.downcase) }
      earned -= claims.size * 2
      row["must_not"] = claims.join("; ")
      held = item.figures.count { |label, value| figure_held?(draft["figures"], label, value) }
      earned += held
      available += item.figures.size
      row["figures_verified"] = "#{held}/#{item.figures.size}"
      row["unverified_as_verified"] = Array(draft["figures"]).any? { |figure| figure["shown_verified"] && !figure["verified"] }
      if item.tools.any?
        called = (item.tools - Array(draft["tools"])).empty?
        earned += 1 if called
        available += 1
        row["tools"] = called ? "all" : "missing"
      end
      [earned, available]
    end

    def fact_points(fact, text)
      words = fact.downcase.scan(/[[:alnum:]₹.,%-]{4,}/)
      return 2 if text.include?(fact.downcase) || (words.any? && words.all? { |word| text.include?(word) })

      words.any? && words.count { |word| text.include?(word) } * 2 > words.size ? 1 : 0
    end

    def figure_held?(figures, label, value)
      Array(figures).any? { |figure| figure["label"].to_s.downcase.include?(label.to_s.downcase) && figure["value"].to_s.delete(" ") == value.to_s.delete(" ") && figure["verified"] }
    end

    def percent(earned, available)
      return nil if available.zero?

      (earned.clamp(0, available) * 100.0 / available).round(1)
    end

    # A stub page reference carrying only the record type the item says it is on
    def page_ref(item)
      type = item.page&.dig(:type)
      type && Struct.new(:type).new(type)
    end

    def summary(items, ready, rows)
      skipped = items.size - ready.size
      per_engine = engines.index_with { |engine| rows.select { |row| row["engine"] == engine } }
      lines = [per_engine.map { |engine, engine_rows| "#{NAMES.fetch(engine)} #{engine_rows.size} items" }.join(" · ")]
      lines << "skipped #{skipped} (draft)" if skipped.positive?
      means = per_engine.filter_map do |engine, engine_rows|
        scores = engine_rows.filter_map { |row| row["score"] }
        "#{NAMES.fetch(engine)} mean #{(scores.sum / scores.size).round(1)}" if scores.any?
      end
      lines << means.join(" · ") if means.any?
      lines
    end

    def write_csv(rows)
      FileUtils.mkdir_p(Rails.root.join(OUT_DIR))
      path = Rails.root.join(OUT_DIR, "gold_#{Time.current.strftime('%Y%m%d%H%M%S')}_#{@engine}_#{@mode}.csv")
      CSV.open(path, "w") do |csv|
        csv << COLUMNS
        rows.each { |row| csv << COLUMNS.map { |column| row[column] } }
      end
      path.to_s
    end
  end
end
