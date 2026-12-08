# Checks every stored Word template once, for the template_checks:backfill rake task
# (openspec/changes/add-sablon-template-check, design D14). Reads files only: never changes a template,
# never notifies, never refuses. A dry run (the default) stores nothing and only reports.
# Worked examples E25, E26.
class TemplateCheckBackfill
  Report = Struct.new(:checked, :with_problems, :rule_counts, :stopped, :skipped, keyword_init: true) do
    # "3 checked, 1 with problems (rule 1: 1)"
    def summary
      rules = rule_counts.sort.map { |rule, n| "rule #{rule}: #{n}" }.join(", ")
      "#{checked} checked, #{with_problems} with problems#{" (#{rules})" if rules.present?}"
    end
  end

  def self.call(entity_id: nil, execute: false, io: $stdout)
    new(entity_id:, execute:, io:).call
  end

  def initialize(entity_id:, execute:, io:)
    @entity_id = entity_id
    @execute = execute
    @io = io
    @report = Report.new(checked: 0, with_problems: 0, rule_counts: Hash.new(0), stopped: [], skipped: 0)
  end

  def call
    templates.find_each(batch_size: 100) { |document| check(document) }
    @io.puts(@report.summary)
    @report.stopped.each { |line| @io.puts("  stops generation: #{line}") }
    @io.puts("  #{@report.skipped} could not be downloaded") if @report.skipped.positive?
    @io.puts(@execute ? "Stored." : "Dry run - nothing stored. Run again with EXECUTE=1 to store.")
    @report
  end

  private

  # Template rows, only the columns the check needs (documents is a large table). Document's
  # after_initialize (#init) reads send_email, approved and sent_for_esign, so they are loaded too.
  def templates
    scope = Document.where(template: true)
                    .select(:id, :entity_id, :name, :file_data, :template, :send_email, :approved, :sent_for_esign)
    @entity_id ? scope.where(entity_id: @entity_id) : scope
  end

  def check(document)
    return unless document.word_document?
    # A re-run does not check a file again
    return if @execute && TemplateCheck.current_for(document)

    result = document.file.download { |file| SablonTemplateCheck.call_file(file.path) }
    tally(document, result)
    TemplateCheck.record!(document, result, source: "backfill") if @execute
  rescue Shrine::FileNotFound, Errno::ENOENT => e
    Rails.logger.warn { "[TemplateCheckBackfill] document #{document.id}: #{e.class}" }
    @report.skipped += 1
  end

  def tally(document, result)
    @report.checked += 1
    return if result.clean?

    @report.with_problems += 1
    result.problems.map(&:rule).uniq.each { |rule| @report.rule_counts[rule] += 1 }
    @report.stopped << "#{document.id} #{document.name}" if result.stop_count.positive?
  end
end
