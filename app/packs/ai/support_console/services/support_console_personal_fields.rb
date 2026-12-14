# frozen_string_literal: true

require "yaml"

# The Support Console's personal-fields list (config/support_console/personal_fields.yml): which
# columns identify a person, and the patterns that find personal values in text.
#
# Rails uses the detectors to clean questions (SupportConsoleQuestionCleaner). SupportConsoleCodeArchive
# uses #resolve to write personal_fields.json, which the support machine's data tool reads.
#
# @see openspec/changes/support-console-no-pii/design.md (card ① Personal-fields list)
class SupportConsolePersonalFields
  PATH = Rails.root.join("config/support_console/personal_fields.yml")
  # Column types that can hold a personal value. Numbers and flags never do.
  VALUE_TYPES = %w[string text json date datetime binary virtual].freeze
  LONG_TYPES = %w[text json binary].freeze

  # @return [SupportConsolePersonalFields] the running app's list, read once
  def self.current
    @current ||= new(PATH)
  end

  # A conversation's "Hide personal data from the AI" choice, stored with its first question and never
  # changed. Conversations from before the choice existed have none: visible, as they always were (E57).
  # Without a question yet, nothing has been chosen: hidden (E82).
  #
  # @param first_question [AgentChatMessage, nil]
  # @return [Boolean]
  def self.hidden?(first_question)
    first_question.nil? || first_question.metadata&.dig("hide_pii") == true
  end

  # @param path [String, Pathname]
  # @raise [Psych::Exception] X2 — malformed YAML
  def initialize(path)
    @config = YAML.safe_load_file(path)
  end

  # @return [Array<Array(String, Regexp)>] [kind, pattern] pairs, in the order they are tried
  def detectors
    %w[everywhere text_only].flat_map { |group| @config["detectors"][group].to_a }
                            .map { |kind, source| [kind, Regexp.new(source, Regexp::IGNORECASE)] }
  end

  # Works out how every column of a schema reaches the AI.
  #
  # @param schema_path [String] a db/schema.rb
  # @return [Hash] "columns" => { table => { column => treatment } } (plain columns left out; names
  #   lowercased, as the SQL rules compare them), the patterns, and "unlisted": columns treated as
  #   personal only because of their name
  def resolve(schema_path)
    unlisted = []
    columns = schema_columns(schema_path).transform_values { |cols| cols.to_h { |column| [column[:name].downcase, treatment(column)] } }
    columns.each do |table, cols|
      cols.each { |column, value| unlisted << "#{table}.#{column}" if value == :guessed }
      cols.transform_values! { |value| value == :guessed ? "personal:id_number" : value }
      cols.delete_if { |_column, value| value == "plain" }
    end

    { "columns" => columns.reject { |_table, cols| cols.empty? }, "unlisted" => unlisted.sort,
      "reply_keys" => @config.dig("reply_keys", "keys"), "custom_field_key_pattern" => @config["custom_field_key_pattern"],
      "detectors" => @config["detectors"] }
  end

  private

  # @param column [Hash] :table, :name, :type
  # @return [String, Symbol] "plain", "personal:<kind>", "text:<group>", "json:custom", "json:reply",
  #   or :guessed when only the name looks personal (E1)
  def treatment(column)
    name = column[:name].downcase
    override = @config["tables"]["#{column[:table]}.#{name}"]
    return override if override
    return "plain" unless VALUE_TYPES.include?(column[:type])

    # Credentials first: some are ordinary short columns.
    return "text:never" if name.match?(/#{@config['secret_name_pattern']}/)

    kind = kinds[name]
    return "personal:#{kind}" if kind
    return "json:custom" if name == "json_fields"
    return "json:reply" if @config.dig("reply_keys", "columns").include?(name)
    return "text:safe" if @config["text"]["safe"].include?(name)
    return "text:cleaned" if @config["text"]["cleaned"].include?(name)
    # E3, E4 — long text nobody has grouped is never shown.
    return "text:never" if LONG_TYPES.include?(column[:type])
    # E2 — looks personal, but someone has said it is not.
    return "plain" if @config["plain"].include?(name)

    name.match?(/#{@config['personal_name_pattern']}/) && column[:type] == "string" ? :guessed : "plain"
  end

  # @return [Hash{String => String}] column name → kind
  def kinds
    @kinds ||= @config["personal"].flat_map { |kind, names| names.map { |name| [name, kind] } }.to_h
  end

  # @return [Hash{String => Array<Hash>}] table → its columns
  def schema_columns(schema_path)
    File.read(schema_path).scan(/^\s*create_table "([^"]+)".*?\n(.*?)^\s*end$/m).to_h do |table, body|
      [table, body.scan(/^\s*t\.(\w+) "([^"]+)"/).map { |type, name| { table: table, name: name, type: type } }]
    end
  end
end
