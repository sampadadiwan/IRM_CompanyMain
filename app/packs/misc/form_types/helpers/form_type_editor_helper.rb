# The custom form editor (form_types/_form): a list of fields on the left and one field's settings on the right.
# Only the screen changed — every input keeps the name and id the old stacked form used, so FormTypesController#update
# and form_type_params receive exactly what they always did. These helpers supply the plain-language labels and the
# option lists the editor's dropdowns and pickers need.
module FormTypeEditorHelper
  # Field types offered in the Type dropdown, value => friendly label. The values are what is stored; only the
  # labels are new. Calculation stays support-only, as before.
  FCF_TYPE_LABELS = {
    "TextField" => "Text",
    "TextArea" => "Long text",
    "NumberField" => "Number",
    "Money" => "Money",
    "DateField" => "Date",
    "Select" => "Dropdown",
    "DataList" => "Dropdown with typing",
    "Radio" => "Radio buttons",
    "MultiSelect" => "Multi select",
    "CheckBox" => "Check box",
    "File" => "File upload",
    "Header" => "Section heading",
    "GridColumns" => "Grid columns",
    "Calculation" => "Calculation"
  }.freeze

  # Condition criteria, stored value => the words used in the "Only when [field] [is] [value]" sentence
  FCF_CRITERIA_LABELS = {
    "eq" => "is", "not_eq" => "is not", "contains" => "contains",
    "lt" => "is less than", "lte" => "is at most", "gt" => "is more than", "gte" => "is at least"
  }.freeze

  # [label, value] pairs for the Type dropdown. An older type with no current name (fcf_type_value) is kept as its own
  # option, so saving never silently turns it into whichever option happens to come first.
  def fcf_type_options(field)
    types = FCF_TYPE_LABELS.keys
    types -= ["Calculation"] unless current_user.support? || Rails.env.local?
    options = types.map { |type| [FCF_TYPE_LABELS[type], type] }
    current = fcf_type_value(field)
    options.unshift(["#{current} (older type)", current]) if current.present? && types.exclude?(current)
    options
  end

  # The type the dropdown starts on. Older fields store a few types under their former name ("text_field"); those are
  # shown as the current type they mean ("TextField"), because the model only accepts current names and any save of
  # the form re-validates every field. A type with no current name is left as it is.
  def fcf_type_value(field)
    current = field.field_type.to_s
    return current if current.blank? || FCF_TYPE_LABELS.key?(current)

    FCF_TYPE_LABELS.key?(current.camelize) ? current.camelize : current
  end

  # Whether the editor lists this field at all: Calculation / GridColumns only for CapHive support (whatever the URL
  # says); regulatory fields CapHive marks internal only for
  # support, or with ?debug / ?internal. A firm's own Internal fields are always listed, or it could not undo the flag. Shared by the page and, for the first
  # half, FormCustomFieldPolicy#editor_pane? (which guards fetching a field's settings by URL)
  def fcf_shown_in_editor?(fcf)
    return false if fcf.field_type.in?(FormCustomField::HIDDEN_FIELDS) && !current_user.support?

    !(fcf.internal && fcf.reg_env.present?) || current_user.support? || params[:debug].present? || params[:internal].present?
  end

  # A saved field's settings are fetched when it is opened (FormTypesController#field_pane) — unless this request holds
  # something for it the database does not: a failed save's typed values or errors, a removal, or a new field. Those
  # are rendered in the page, so nothing typed is lost (LP-E2). A position or step alone lives in the page anyway.
  def fcf_lazy_pane?(fcf)
    fcf.persisted? && fcf.errors.empty? && !fcf.marked_for_destruction? && (fcf.changed - %w[position step]).empty?
  end

  # What the editor's list, search and "Only when" need about a field whose settings are not loaded — the same facts
  # fcf_editor_controller#fieldOf reads from a loaded field's inputs, worked out as those inputs would start
  def fcf_facts(fcf)
    # The Type dropdown starts on fcf_type_value; a browser shows the first option when that value is not offered
    options = fcf_type_options(fcf)
    type, type_label = options.detect { |_label, value| value == fcf_type_value(fcf) }&.reverse || options.first&.reverse
    { label: fcf.label.to_s.strip, name: fcf.name.to_s.strip, type:, typeLabel: type_label,
      required: fcf.required == true, readOnly: fcf.read_only == true, hidden: fcf.hidden == true,
      # The editor turns "Show in filter" off for a type that cannot be a filter
      filter: fcf.filter_in_search == true && FormCustomField::UNFILTERABLE_TYPES.exclude?(type),
      conditional: fcf.condition_on.present?, someUsers: fcf.show_user_ids.to_s.strip.present?,
      help: fcf.help_text.to_s.strip, meta: fcf.meta_data.to_s }
  end

  # validation_rules key => how the FormType show page names it (the editor's "More checks" labels)
  FCF_RULE_LABELS = {
    "min_length" => "Min length", "max_length" => "Max length", "min_value" => "Min value", "max_value" => "Max value",
    "min_date" => "Min date", "max_date" => "Max date", "min_selections" => "Min selections",
    "max_selections" => "Max selections", "pattern" => "Pattern", "format" => "Format", "unique" => "Unique",
    "integer_only" => "Whole numbers only", "allowed_extensions" => "File types", "max_size_mb" => "Max size (MB)",
    "error_message" => "Error message"
  }.freeze

  # The field's checks as one line for the show page's Properties column ("Min length 2, Max length 5, Unique"), or
  # nil when it has none. The payout mark lives in validation_rules but is not a check (FormCustomField#payout_field).
  def fcf_rules_summary(fcf)
    rules = (fcf.validation_rules || {}).except("payout_field").compact_blank
    return if rules.empty?

    # Switches read as their name alone; the rest as "Name value" (values escaped by safe_join)
    parts = rules.map do |key, value|
      label = FCF_RULE_LABELS.fetch(key, key.humanize)
      value == true ? label : "#{label} #{value}"
    end
    safe_join(parts, ", ")
  end

  # data- attributes that carry a field's text rules to the browser check on the record form
  # (form_custom_fields_controller#checkCustomFields): the format shortcut as a JS pattern (no HTML attribute holds
  # it, and the field may have its own Pattern too) and the Custom Error Message. A <textarea> has no pattern
  # attribute, so its Pattern (regex) travels here as well.
  def fcf_text_rule_data(field, textarea: false)
    rules = field.validation_rules || {}
    data = { fcf_error_message: rules["error_message"].presence }
    if (format = FormCustomField.format_js_pattern(rules["format"]))
      data.merge!(fcf_format: rules["format"], fcf_format_pattern: format[0], fcf_format_flags: format[1])
    end
    data[:fcf_pattern] = rules["pattern"].presence if textarea
    data.compact
  end

  # [label, value] pairs for the condition's criteria dropdown
  def fcf_criteria_options
    FCF_CRITERIA_LABELS.map { |value, label| [label, value] }
  end

  def fcf_type_label(field_type)
    FCF_TYPE_LABELS.fetch(field_type.to_s, field_type.to_s)
  end

  # The heading each wizard step gets in the list and in the Step dropdown, by enum key. Steps 4–9 carry the form's
  # own step labels when set ("Step 4 · Bank details"); "end" is the default step every field starts on.
  def fcf_step_labels(form_type)
    FormCustomField.steps.keys.index_with do |key|
      number = FormCustomField.steps[key]
      case key
      when "end" then [fcf_named_step(form_type, 3), "(Default)"].join(" ")
      when "one", "two", "three" then fcf_named_step(form_type, number)
      else
        custom = form_type.step_labels.presence&.fetch(number.to_s, nil)
        custom.present? ? "Step #{number} · #{custom}" : "Step #{number} (Extra)"
      end
    end
  end

  # "Step 1" or, when a KYC form type has renamed step 1, "Step 1 · Investor details"
  def fcf_named_step(form_type, number)
    custom = form_type.custom_step_label(number)
    custom.present? ? "Step #{number} · #{custom}" : "Step #{number}"
  end

  # [label, key] pairs for the Step dropdown, in the order the list shows the steps (the stored step number)
  def fcf_step_options(form_type)
    labels = fcf_step_labels(form_type)
    FormCustomField.steps.sort_by { |_key, number| number }.map { |key, _number| [labels[key], key] }
  end

  # The fields a condition may depend on: the standard fields FormCustomField#condition_on_custom_field accepts for
  # this record type, then the form's own custom fields. Memoised per request — the partial renders once per field.
  def fcf_condition_fields(form_type)
    @fcf_condition_fields ||= {}.compare_by_identity
    @fcf_condition_fields[form_type] ||= begin
      custom = form_type.form_custom_fields.reject(&:marked_for_destruction?).filter_map do |fcf|
        [fcf.human_label, fcf.name] if fcf.name.present?
      end
      fcf_standard_condition_fields(form_type) + custom
    end
  end

  # The standard (non custom) fields a condition may use — only these, per FormCustomField#condition_on_custom_field.
  # Document "template" is the Template toggle: its value is "true"/"false" (e.g. document_name_pattern shown
  # only on templates is "Only when Template (standard field) equals true").
  def fcf_standard_condition_fields(form_type)
    { "Investor" => [["Category (standard field)", "category"]],
      "InvestorKyc" => [["KYC type (standard field)", "kyc_type"]],
      "Document" => [["Template (standard field)", "template"]] }.fetch(form_type.name.to_s, [])
  end

  # [label, value] pairs for one field's "Only when" dropdown AS RENDERED: blank (always) and the current value only,
  # even when it matches nothing — shown as typed so opening and saving the form loses nothing.
  #
  # The full candidate list is NOT repeated in every field's pane: with N fields that is N×N <option>s (236 fields ≈
  # 56,000 options, megabytes of HTML), which froze the browser on large KYC forms. The list goes to the page once
  # (fcf_condition_fields, the editor's conditions value) and fcf_editor_controller#buildConditionOptions fills the
  # dropdown when a field is opened — which it already did, to add fields created but not yet saved.
  def fcf_condition_options(form_type, field)
    current = field.condition_on
    return [["— always —", ""]] if current.blank?

    # The current value's label from the memoised name => label index (a field never conditions on itself, so its
    # own name is "not a field on this form", as before)
    label = fcf_condition_labels(form_type)[current] unless current == field.name
    [["— always —", ""], [label || "#{current} (not a field on this form)", current]]
  end

  # name => label for every condition candidate, built once per request from fcf_condition_fields
  def fcf_condition_labels(form_type)
    @fcf_condition_labels ||= {}.compare_by_identity
    @fcf_condition_labels[form_type] ||= fcf_condition_fields(form_type).to_h { |label, name| [name, label] }
  end

  # The firm's users for the "Visible to" picker, as [id, "Name (email)"]. One query; the picker is built in the
  # browser from this list so it is not repeated inside every field's pane.
  def fcf_user_options(form_type)
    User.where(entity_id: form_type.entity_id).order(:first_name, :last_name)
        .pluck(:id, :first_name, :last_name, :email)
        .map do |id, first, last, email|
          # A user with no name on file is shown by email alone
          name = "#{first} #{last}".squish
          [id, name.present? ? "#{name} (#{email})" : email]
        end
  end
end
