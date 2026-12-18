# frozen_string_literal: true

require "csv"

module JarvisGold
  # `rake jarvis:gold:import FILE= [ENTITY_ID=]` (design D50): turns anonymised ticket rows into DRAFT items. Kept for later; nothing in
  # this change depends on it (owner decision 2026-12-18, no production tickets). A row with personal data is refused by name of the
  # kind found, never by echoing the data; a row already imported (same ticket_ref) is skipped.
  class Importer
    REQUIRED = %w[ticket_ref question].freeze
    COLUMNS = %w[ticket_ref asked_on channel question page_hint what_was_wrong resolution topic].freeze
    CHECKS = {
      "email" => /[[:alnum:]._%+-]+@[[:alnum:].-]+\.[a-z]{2,}/i,
      "phone" => /(?<!\d)(?:\+?\d[\s-]?){10,12}(?!\d)/,
      "PAN" => /\b[A-Z]{5}\d{4}[A-Z]\b/,
      # a 9 to 18 digit run that is not a phone number length found above
      "account number" => /(?<!\d)\d{11,18}(?!\d)/
    }.freeze

    Report = Struct.new(:lines, :imported, :already, :refused, keyword_init: true)

    # @param path [String]
    # @param entity_id [Integer, nil] when given, names of the firm's investors and funds also make a row refused
    # @return [Report]
    # @raise [ArgumentError] a missing file or column
    def self.call(path:, entity_id: nil) = new(path, entity_id).call

    def initialize(path, entity_id)
      @path = path
      @entity_id = entity_id
    end

    def call
      raise ArgumentError, "#{File.basename(@path)}: file not found" unless File.exist?(@path)

      table = CSV.read(@path, headers: true)
      missing = REQUIRED - table.headers.to_a
      raise ArgumentError, "#{File.basename(@path)}: missing columns #{missing.join(', ')}" if missing.any?

      names = firm_names
      report = Report.new(lines: [], imported: 0, already: 0, refused: 0)
      existing = Item.all.filter_map(&:ticket_ref)
      table.each.with_index(2) { |row, number| import_row(row, number - 1, names, existing, report) }
      report.lines << summary(report)
      report
    end

    private

    def import_row(row, number, names, existing, report)
      question = row["question"].to_s.strip
      return refuse(report, "Row #{number}: question is blank") if question.empty?

      problems = problems_in(row.to_h.values_at(*COLUMNS).join(" "), names)
      return refuse(report, "Row #{number}: anonymise before importing (#{problems.join(', ')})") if problems.any?

      ref = row["ticket_ref"].to_s.strip
      if existing.include?(ref)
        report.already += 1
        return
      end

      write(row, question, ref)
      existing << ref
      report.imported += 1
    end

    def problems_in(text, names)
      found = CHECKS.select { |_kind, pattern| text.match?(pattern) }.keys
      found << "name" if names.any? { |name| text.downcase.include?(name) }
      found
    end

    def refuse(report, line)
      report.lines << line
      report.refused += 1
    end

    def write(row, question, ref)
      id = Item.next_id
      item = { "id" => id, "status" => "draft", "source" => %w[ticket escalation].include?(row["channel"]) ? row["channel"] : "ticket",
               "ticket_ref" => ref, "question" => question, "scenario" => "",
               "notes" => [row["topic"], row["what_was_wrong"], row["resolution"]].compact_blank.join(" | ").presence,
               "expect" => { "type" => "A" } }.compact
      File.write(Item.dir.join("#{id}.yml"), "# Draft from a ticket: add scenario and expect, then set status ready.\n#{item.to_yaml.delete_prefix("---\n")}")
    end

    def summary(report)
      text = "Imported #{report.imported}"
      text += " · #{report.already} already present" if report.already.positive?
      text += " · #{report.refused} need anonymising" if report.refused.positive? || report.already.zero?
      text
    end

    # The firm's investor and fund names, lower-cased, when ENTITY_ID is given (run where that data is)
    def firm_names
      return [] unless @entity_id

      (Investor.where(entity_id: @entity_id).pluck(:investor_name) + Fund.where(entity_id: @entity_id).pluck(:name))
        .compact.map { |name| name.to_s.downcase }.select { |name| name.length > 3 }
    end
  end
end
