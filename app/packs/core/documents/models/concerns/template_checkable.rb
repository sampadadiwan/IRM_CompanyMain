# The Template Check on a Document (openspec/changes/add-sablon-template-check, card ①, design D4, D15).
#
# - A Word template is checked whenever its file is created or replaced - from the form, the JSON API,
#   imports or onboarding - and refused when the check finds any problem (H1, E1, X2). Always on: there
#   is no switch (D15).
# - A save that does not change the file (a rename, E2), a non-template (E4) or a non-Word template
#   (E3) is never checked.
# - The result is stored (TemplateCheck, source "upload") once the file sits in permanent storage: the
#   Shrine id changes when the cached upload is promoted, and the stored row is keyed by it.
module TemplateCheckable
  extend ActiveSupport::Concern

  WORD_MIME = "application/vnd.openxmlformats-officedocument.wordprocessingml.document".freeze

  included do
    has_many :template_checks, dependent: :delete_all

    # The result of the check made by this save's validation (the form lists its problems)
    attr_reader :template_check_result

    # Set by the Support Assistant's fix, which stores its own check row in the same transaction (D10)
    attr_accessor :skip_template_check

    validate :template_fields_check, if: :template_file_check_needed?
    after_save_commit :store_template_check
  end

  # A .docx (by name or type) - the only kind of file the merge engine fills in
  def word_document?
    return false unless file

    file.original_filename.to_s.downcase.end_with?(".docx") || file.mime_type == WORD_MIME
  end

  # The stored result for the current file, or nil ("Not checked yet")
  def current_template_check
    TemplateCheck.current_for(self)
  end

  private

  # Only a Word template whose file is being created or replaced (E2–E4)
  def template_file_check_needed?
    template? && !skip_template_check && will_save_change_to_file_data? && word_document?
  end

  # H1, E1, E5–E8, X1–X3 — refuse a template whose file has any problem
  def template_fields_check
    # Memoised per file: a form re-validates the same upload
    unless @template_check_file_id == file.id
      @template_check_result = file.download { |tempfile| SablonTemplateCheck.call_file(tempfile.path) }
      @template_check_file_id = file.id
    end
    return if @template_check_result.clean?

    if @template_check_result.error
      # X1, X3, E7 — not a readable Word file, or too large to check
      errors.add(:base, "This template could not be checked: #{@template_check_result.error}")
    else
      count = @template_check_result.problem_count
      errors.add(:base, "This template has #{count} #{'problem'.pluralize(count)} the merge engine cannot handle.")
    end
  end

  # H2 — stores the clean result once the file has been promoted to permanent storage. The promotion
  # saves the record again (without validation), which runs this callback a second time.
  def store_template_check
    return unless @template_check_result&.clean? && file && file.storage_key.to_s == "store"

    TemplateCheck.record!(self, @template_check_result, source: "upload", user: Current.user || user)
    @template_check_result = nil
  end
end
