# One firm's custom fields per report table, for the Report Builder's column lists,
# types and value reading. A plain object built per request (the controller memoises one)
# or per job, never cached on a class: custom fields belong to one firm, and a class-level
# cache would show one firm's fields to another and keep deleted fields until restart.
#
# Loads all of the firm's form types and their fields in two plucks on first use. A table's
# fields come from every form whose name the table declares (KYCs are stored as IndividualKyc
# and NonIndividualKyc, each with its own forms, plus any InvestorKyc form — the same list
# Workflowable#workflow_rule_form_type_names uses), in every tag, merged by field name:
#   - a field on several forms is one column (its value sits under that name whichever form
#     the record used — E18);
#   - its label is the first non-blank one; when the forms disagree on its type it reads as
#     plain text, shown as entered (E18);
#   - its sources name the forms it is on, shown as a hint when not on all of them (E19).
# GridColumns, Header and File fields hold no value of their own (a File upload is kept as a
# document), so they are never offered (E2).
#
# Design D2, D3 — openspec/changes/report-builder-custom-fields/design.md
# Worked examples H1, E1, E2, E3, E17, E18, E19, X3
class ReportBuilderCustomFields
  CUSTOM_FIELDS = "custom_fields".freeze
  NUMBER_TYPES = WithCustomField::NUMERIC_FIELD_TYPES
  HIDDEN_TYPES = %w[gridcolumns header file].freeze
  # The forms disagree on the field's type: read and shown as text (E18)
  MIXED = "Mixed".freeze
  DEFAULT_TAG = "Default".freeze
  # Forms named in a hint before "+N more"; the badge tooltip lists them all (E19)
  HINT_FORMS = 2

  # One custom field as the Report Builder sees it.
  #   sources      — the forms it is on, e.g. ["Individual", "Non individual (SEBI)"]
  #   other_labels — labels other forms give it
  #   hint         — sources in short, or nil when it is on every form of its table
  Field = Data.define(:name, :label, :field_type, :options, :sources, :other_labels, :hint) do
    # :number / :date / :boolean / :text — the report column's type
    def base_type
      return :number if NUMBER_TYPES.include?(field_type)
      return :date if field_type == "DateField"
      # E9 — a check box with its own two labels shows them, as the record page does
      return (two_labels? ? :text : :boolean) if field_type == "CheckBox"

      :text
    end

    # The stored value as the column shows it; never raises. E8 — a number that can't be
    # read stays as entered (and sorts as blank); E20 — a list of choices reads "A, B"
    def cast(raw)
      return nil if raw.nil? || raw == "null" || (raw.respond_to?(:empty?) && raw.empty?)
      return join_list(raw) if raw.is_a?(Array)

      case field_type
      when "CheckBox" then cast_check_box(raw)
      when "DateField" then cast_date(raw)
      when "MultiSelect" then cast_list_text(raw)
      else
        base_type == :number ? cast_number(raw) : raw.to_s
      end
    end

    # "From: Individual, Non individual (SEBI)" plus any other labels — the Custom badge's tooltip
    def source_title
      title = "A field your firm added to #{sources.one? ? 'the' : 'these'} form#{'s' unless sources.one?}: #{sources.join(', ')}"
      other_labels.any? ? "#{title}. Also labelled #{other_labels.map { |l| "\"#{l}\"" }.join(', ')}" : title
    end

    private

    def two_labels?
      options.size == 2
    end

    def join_list(values)
      values.map(&:to_s).compact_blank.join(", ")
    end

    # A multi-select read in SQL comes back as its JSON text, e.g. '["Equity", "Debt"]' (E20)
    def cast_list_text(raw)
      text = raw.to_s
      return text unless text.start_with?("[")

      list = JSON.parse(text)
      list.is_a?(Array) ? join_list(list) : text
    rescue JSON::ParserError
      text
    end

    def cast_number(raw)
      return raw if raw.is_a?(BigDecimal)

      BigDecimal(raw.to_s.strip)
    rescue ArgumentError, TypeError
      raw
    end

    def cast_date(raw)
      value = WithCustomField.normalize_date_value(raw)
      value.is_a?(String) && WithCustomField::ISO_DATE.match?(value) ? Date.iso8601(value) : value
    rescue ArgumentError
      raw
    end

    # Same truth values and labels as form_custom_fields/display/_check_box
    def cast_check_box(raw)
      ticked = ["true", true, "1", 1].include?(raw)
      unticked = ["false", false, "0", 0].include?(raw)
      if two_labels?
        return options[0] if ticked
        return options[1] if unticked

        return raw.to_s
      end
      return true if ticked
      return false if unticked

      raw.to_s
    end
  end

  def initialize(entity)
    @entity = entity
  end

  # The firm's custom fields for a report table, sorted by label; [] without a firm or form
  # @param klass [Class] e.g. InvestorKyc
  # @return [Array<Field>]
  def fields_for(klass)
    return [] unless klass

    @fields ||= {}
    @fields[klass.name] ||= merged_fields(form_names(klass))
  end

  # One field by name, or nil when the firm has no such field on that table (E10)
  def field(klass, name)
    fields_for(klass).find { |f| f.name == name.to_s }
  end

  private

  # The FormType names whose fields belong to a table: declared by the table (InvestorKyc lists
  # its STI names), else its base class name (E17)
  def form_names(klass)
    klass.respond_to?(:workflow_rule_form_type_names) ? klass.workflow_rule_form_type_names : [klass.base_class.name]
  end

  # The firm's forms [{ id:, name:, tag: }] by id, and their usable fields in form then position
  # order — two queries, once per instance
  def forms
    load_rows
    @forms
  end

  def rows
    load_rows
    @rows
  end

  def load_rows
    return if @rows

    @forms = @entity ? FormType.where(entity_id: @entity.id).order(:id).pluck(:id, :name, :tag).map { |id, name, tag| { id:, name:, tag: } } : []
    @rows = if @forms.any?
              FormCustomField.where(form_type_id: @forms.pluck(:id)).where.not(field_type: nil)
                             .order(:form_type_id, :position)
                             .pluck(:form_type_id, :name, :label, :field_type, :meta_data)
                             .reject { |_, name, _, type, _| name.blank? || HIDDEN_TYPES.include?(type.to_s.downcase) }
            else
              []
            end
  end

  def merged_fields(names)
    table_forms = forms.select { |f| names.include?(f[:name]) }
    return [] if table_forms.empty?

    by_id = table_forms.index_by { |f| f[:id] }
    entries = rows.select { |form_type_id, *| by_id.key?(form_type_id) }
    entries.group_by { |_, name, *| name }.map do |name, list|
      build_field(name, list, by_id, table_forms, names)
    end.sort_by { |f| f.label.downcase }
  end

  def build_field(name, list, by_id, table_forms, names)
    labels = list.map { |_, _, label, *| label.to_s.strip }.compact_blank.uniq
    types = list.map { |_, _, _, type, _| type }.uniq
    field_type = types.one? ? types.first : MIXED
    on_forms = list.map { |form_type_id, *| by_id[form_type_id] }.uniq
    sources = on_forms.map { |form| form_label(form, names) }.uniq
    meta_data = list.first[4]

    Field.new(name: name, label: labels.first || name.humanize.titleize, field_type: field_type,
              options: options_for(field_type, meta_data), sources: sources, other_labels: labels.drop(1),
              hint: hint(sources, on_forms.size, table_forms.size))
  end

  # A form as the picker names it: "Individual", "Non individual (SEBI)"; a table with one form
  # name (e.g. commitments' Default and Feeder forms) names only the tag (E1, E19)
  def form_label(form, names)
    tag = form[:tag].to_s.strip
    return tag.presence || DEFAULT_TAG if names.one?

    base = ReportBuilder::Wizard.model_label(form[:name]).delete_suffix(" KYC")
    tag.blank? || tag == DEFAULT_TAG ? base : "#{base} (#{tag})"
  end

  # Shown only when the field is on some of its table's forms, not all (E19)
  def hint(sources, on_count, forms_count)
    return nil if forms_count <= 1 || on_count == forms_count

    shown = sources.first(HINT_FORMS).join(", ")
    sources.size > HINT_FORMS ? "#{shown} +#{sources.size - HINT_FORMS} more" : shown
  end

  # Only a check box's options change how it shows; FormCustomField#options parses them
  def options_for(field_type, meta_data)
    return [] unless field_type == "CheckBox"

    FormCustomField.new(field_type: field_type, meta_data: meta_data).options
  end
end
