# frozen_string_literal: true

# One question of the gold set (openspec/changes/add-jarvis-slow-brain, design D50 and "Gold question set"): what a GP would ask,
# what type the router must give it, and what a right answer must contain. Items are reviewed YAML under config/jarvis/gold/items,
# one file each, so the score is repeatable and a change to an item is a code review.
#
# Sources (owner decision 2026-12-18, no production tickets): "synthetic" (G01-G30), "skill" / "faq" (written from the Support
# Assistant's skills and the user-guide FAQs) and "staging" (a question the team asked on staging, promoted by JarvisGold::Promoter).
# "ticket" and "escalation" stay for `rake jarvis:gold:import`, which nothing depends on.
module JarvisGold
  class Item
    DIR = Rails.root.join("config/jarvis/gold/items").freeze
    STATUSES = %w[draft ready].freeze
    SOURCES = %w[synthetic skill faq staging ticket escalation].freeze
    TYPES = %w[A B C].freeze
    # Demo firms that already hold the records a question is about, so it needs no scenario built for it. Never a client's firm
    STANDING_FIRMS = ["Demo Capital 1", "Banyan Ridge Capital"].freeze
    KINDS = %w[figure list why how_to judgement trap].freeze
    PERSONAS_FILE = Rails.root.join("config/jarvis/gold/personas.yml").freeze
    ID_FORMAT = /\AG\d{2,4}\z/

    class Invalid < StandardError; end

    ATTRIBUTES = %i[id status source ticket_ref question page type playbook facts must_not figures tools scenario firm notes
                    area persona login kind follows rationale truth].freeze
    attr_reader(*ATTRIBUTES)

    class << self
      # Where the items are read from and written to; a feature points it at a temporary folder
      attr_writer :dir

      def dir = Pathname(@dir || DIR)

      # @return [Array<Item>] every item, ordered by id; a file that fails validation raises Invalid naming the file
      def all
        Dir.glob(File.join(dir.to_s, "*.yml")).map { |path| load_file(path) }.sort_by { |item| item.id.delete("G").to_i }
      end

      # @return [Array<Item>] the items a score runs
      def ready = all.select(&:ready?)

      def find(id) = all.find { |item| item.id == id }

      # @return [Hash{String => Integer}] ready and draft items per expected type, e.g. {"A"=>7, "B"=>7, "C"=>16}
      def type_counts = all.group_by(&:type).transform_values(&:size).sort.to_h

      # Items as they are asked: a follow-up ("and Fund II?") comes after the question it follows, in the same sitting
      # @param items [Array<Item>]
      # @return [Array<Array<Item>>] one list per sitting. A follow-up whose question is not among the items is left out: asked cold it means nothing
      def sittings(items)
        after = items.select(&:follows).group_by(&:follows)
        items.reject(&:follows).map { |first| chain(first, after) }
      end

      # persona => the demo firm's user who asks: what an answer may hold depends on who is signed in
      def personas = @personas ||= YAML.safe_load_file(PERSONAS_FILE).fetch("personas").freeze

      # @param path [String]
      # @return [Item]
      def load_file(path)
        data = YAML.safe_load_file(path, permitted_classes: [], aliases: false) || {}
        new(data.deep_symbolize_keys, path: path)
      end

      # The next free id: G + number, never reused
      def next_id
        highest = all.map { |item| item.id.delete("G").to_i }.max.to_i
        format("G%02d", highest + 1)
      end

      private

      def chain(item, after) = [item, *after.fetch(item.id, []).flat_map { |next_one| chain(next_one, after) }]
    end

    # @param data [Hash] the parsed YAML
    # @raise [Invalid]
    def initialize(data, path: nil)
      @path = path
      expect = data[:expect].to_h
      @id = data[:id].to_s
      @status = data[:status].to_s
      @source = data[:source].to_s
      @ticket_ref = data[:ticket_ref]
      @question = data[:question].to_s
      @page = data[:page]
      @type = expect[:type].to_s
      @playbook = expect[:playbook]
      @facts = Array(expect[:facts])
      @must_not = Array(expect[:must_not])
      @figures = expect[:figures].to_h
      @tools = Array(expect[:tools])
      @scenario = data[:scenario].to_s
      @firm = data[:firm].presence
      @notes = data[:notes]
      @area, @persona, @kind, @follows, @rationale = data.values_at(:area, :persona, :kind, :follows, :rationale)
      # Whose login: the persona's, unless the question is about what somebody else may see
      @login = data[:login] || self.class.personas.dig(@persona, "login")
      @truth = data[:truth].to_h.transform_keys(&:to_s)
      validate!
    end

    def ready? = status == "ready"

    # Asked of the records one of the standing demo firms already has
    def standing? = firm.present?

    # The facts with today's figures: each one a truth method works out takes the place of the one typed
    # @param entity [Entity] the firm the question is about
    def facts_on(entity)
      now = truth.to_h { |key, typed| [typed, Truth.call(key, entity:)] }
      return facts if now.empty?

      # All in one pass, so that a figure just put in is not taken for another typed one and changed again
      typed_figures = /(?<![\d.,])(?:#{Regexp.union(now.keys).source})(?![\d.]*\d)/
      facts.map { |fact| fact.gsub(typed_figures) { |typed| now.fetch(typed) } }
    end

    def to_h
      { id:, status:, source:, ticket_ref:, area:, persona:, login: own_login, kind:, question:, follows:, page:, scenario:, firm:, rationale:, notes:, truth:,
        expect: { type:, playbook:, facts:, must_not:, figures:, tools: }.compact_blank }.compact_blank.deep_stringify_keys
    end

    private

    # Written to the file only when it is not the persona's
    def own_login = (login unless login == self.class.personas.dig(persona, "login"))
    def unknown_truth = truth.keys.reject { |key| Truth::METHODS.key?(key.split(" ", 2).first) }

    def validate!
      problems = []
      problems << "id must look like G07" unless id.match?(ID_FORMAT)
      problems << "status must be draft or ready" unless STATUSES.include?(status)
      problems << "source must be one of #{SOURCES.join(', ')}" unless SOURCES.include?(source)
      problems << "question is blank" if question.strip.empty?
      problems << "expect.type must be A, B or C" unless TYPES.include?(type)
      problems << "scenario is blank" if ready? && scenario.empty? && !standing?
      problems << "firm must be one of #{STANDING_FIRMS.join(', ')}" if standing? && STANDING_FIRMS.exclude?(firm)
      problems << "kind must be one of #{KINDS.join(', ')}" if kind && KINDS.exclude?(kind)
      problems << "persona must be one of #{self.class.personas.keys.join(', ')}" if persona && !self.class.personas.key?(persona)
      problems << "truth names no known method: #{unknown_truth.join(', ')}" if unknown_truth.any?
      problems << "id does not match the file name" if @path && File.basename(@path, ".yml") != id
      raise Invalid, "#{@path ? File.basename(@path) : 'item'}: #{problems.to_sentence}" if problems.any?
    end
  end
end
