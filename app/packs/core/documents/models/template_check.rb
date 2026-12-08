# One Template Check result for one template file (openspec/changes/add-sablon-template-check, card ④).
#
# Append-only: every check adds a row - upload, Check now, generation, the backfill, the Support
# Assistant and its fix - and none is ever changed. The current result for a template is the newest row
# for the template's CURRENT file (`file_id` = the Shrine id, new on every upload), so a replaced file
# reads as "not checked yet" until it is checked (design D3). Worked examples H4, E25, E26.
class TemplateCheck < ApplicationRecord
  STATUSES = %w[clean problems unreadable].freeze
  SOURCES = %w[upload check_now generation backfill assistant fix].freeze

  # Raised by DocumentGeneratorBase#convert for a template with a problem that stops generation (E31)
  class Stopped < StandardError; end

  belongs_to :entity
  belongs_to :document
  belongs_to :user, optional: true
  belongs_to :before_fix_document, class_name: "Document", optional: true

  attr_readonly :entity_id, :document_id

  validates :file_id, presence: true, length: { maximum: 255 }
  validates :status, inclusion: { in: STATUSES }
  validates :source, inclusion: { in: SOURCES }
  validates :fix_nonce, length: { maximum: 36 }

  # Rows are written once and never changed
  def readonly?
    persisted?
  end

  # Stores a TemplateCheckResult for the document's current file. `fix_nonce` makes a fix apply single
  # use (unique index, design D9).
  def self.record!(document, result, source:, user: nil, before_fix_document: nil, fix_nonce: nil)
    create!(entity_id: document.entity_id, document:, file_id: document.file.id, status: result.status,
            problem_count: result.problem_count, stop_count: result.stop_count,
            auto_fixable_count: result.auto_fixable_count, result: result.as_json, source:, user:,
            before_fix_document:, fix_nonce:)
  end

  # The newest result for the document's current file, or nil when that file was never checked
  def self.current_for(document)
    return nil unless document&.file

    where(document_id: document.id, file_id: document.file.id).order(created_at: :desc, id: :desc).first
  end

  # The stored result for the document's current file; checks and stores it first when there is none
  # (generation H8, the Support Assistant E48). An unreadable stored file gives nil (E34: generation
  # then proceeds as before and fails, if it fails, with the engine's own error).
  def self.current_or_check!(document, source:, user: nil)
    current_for(document) || check_and_record!(document, source:, user:)
  end

  # Runs the Template Check on the document's stored file and stores the result
  def self.check_and_record!(document, source:, user: nil)
    result = document.file.download { |file| SablonTemplateCheck.call_file(file.path) }
    record!(document, result, source:, user:)
  end

  def problems
    Array(result&.dig("problems"))
  end

  def summary
    result&.dig("summary") || {}
  end

  def clean?
    status == "clean"
  end

  def stops_generation?
    stop_count.positive?
  end

  # Why generation stops, from the first problem that stops it (H7, E31, X8):
  # "the section starting «x:if» has no end"
  def stop_reason
    first = problems.find { |p| p["stops_generation"] }
    return nil unless first

    case first["rule"]
    when 6 then "the section starting «#{first['field']}» has no end"
    when 8 then "the sections at «#{first['field']}» cross, or an end does not match its start"
    when 9 then "#{first['field'].split.map { |f| "«#{f}»" }.join(' and ')} share one line"
    else first["title"].to_s.downcase
    end
  end

  # The run's one message for a template it skipped (H7, E28, X8)
  def generation_stop_message(template_name)
    "'#{template_name}' was not generated: #{stop_reason}. Open its Template check."
  end

  # The run's one warning for a template with problems that do not stop it (H6, H8, E27, E33)
  def generation_warning(template_name)
    "Template '#{template_name}' has #{problem_count} #{'problem'.pluralize(problem_count)} that can put wrong " \
      "content in documents — open its Template check."
  end

  # "2 problems: section with no end (1), sections cross (1)" - for generation messages (H7, X8)
  def problem_titles
    problems.filter_map { |p| p["title"] }.tally.map { |title, n| "#{title.downcase} (#{n})" }.join(", ")
  end
end
