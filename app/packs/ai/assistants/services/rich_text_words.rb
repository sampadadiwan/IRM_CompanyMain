# frozen_string_literal: true

# Which notes or tasks hold a word. Their text is kept as rich text in a table of its own; the old `details` column, which a plain search reads,
# has been empty since, so "who raised SkillSprout" was always answered "nobody" (Dec 27, 2026).
#
# The search never leaves the rows it is given (the user's own scope, already narrowed by the other filters) and looks at no more than MAX_ROWS of
# them. With more it refuses and asks for a narrower question: an answer from part of the rows would read as the whole.
class RichTextWords
  MAX_ROWS = 5_000
  MAX_WORDS = 5

  # @param relation [ActiveRecord::Relation] of a model with `has_rich_text :details` and an old `details` column
  # @param words [Array<String>, String] a row holding any one of them is found; a phrase is looked for as it is
  def initialize(relation, words)
    @relation = relation
    @model = relation.klass
    @words = Array(words).map { |word| word.to_s.squish.downcase }.uniq
  end

  # @return [String, nil] why it cannot be searched
  def problem
    return "`words` needs at least one word to look for, each of two letters or more, e.g. [\"default notice\"]." if @words.empty? || @words.any? { |word| word.length < 2 }

    return self.class.too_many if @words.size > MAX_WORDS

    "More than #{MAX_ROWS} #{@model.model_name.plural.humanize(capitalize: false)} match the other filters, too many to search by their words. Narrow it: a record, a person or dates." if rows.size > MAX_ROWS
  end

  # Dropping the sixth word would answer another question than the one asked
  def self.too_many = "At most #{MAX_WORDS} words or phrases can be looked for at once: pass fewer, or ask twice."

  # @return [Array<Integer>] the ids of the rows whose text holds one of the words
  def ids
    @ids ||= in_rich_text | in_old_column
  end

  private

  def rows
    @rows ||= @relation.unscope(:order, :select, :includes).distinct.limit(MAX_ROWS + 1).pluck("#{@model.table_name}.id")
  end

  def rich_texts = ActionText::RichText.where(record_type: @model.polymorphic_name, name: "details", record_id: rows)

  # The database finds the likely ones; the plain text decides, so that a word inside the markup ("div") is not a match
  def in_rich_text
    rich_texts.where(like("action_text_rich_texts.body")).pluck(:record_id, :body).filter_map { |id, body| id if holds?(body&.to_plain_text) }
  end

  # Rows written before the text moved, and only those: one with rich text shows that instead
  def in_old_column
    found = @model.where(id: rows).where(like("#{@model.table_name}.details")).pluck(:id, Arel.sql("#{@model.table_name}.details"))
    found = found.filter_map { |id, text| id if holds?(ActionText::Content.new(text.to_s).to_plain_text) }
    found.empty? ? [] : found - rich_texts.where(record_id: found).pluck(:record_id)
  end

  def holds?(text)
    plain = text.to_s.squish.downcase
    @words.any? { |word| plain.include?(word) }
  end

  # A phrase may have a tag or a line break between its words; "R&D" is kept as "R&amp;D"
  def like(column)
    patterns = @words.flat_map { |word| [word, ERB::Util.html_escape(word).to_str] }.uniq
                     .map { |word| "%#{word.split.map { |part| ActiveRecord::Base.sanitize_sql_like(part) }.join('%')}%" }
    [patterns.map { "LOWER(#{column}) LIKE ?" }.join(" OR "), *patterns]
  end
end
