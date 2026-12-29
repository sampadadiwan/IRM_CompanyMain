# frozen_string_literal: true

# The filters a lookup accepts beyond the ones its ontology YAML spells out, read from the model itself:
#
#   1. own     — any other attribute the model lets Ransack search (`call_amount`, `kyc_type`)
#   2. related — the same, one belongs_to link away (`investor_category_eq` on a commitment)
#   3. custom  — the company's custom fields marked "Show in filter", as on the index page
#
# The YAML still decides what is described, sorted, grouped and summed; these only filter. Anything not found here is
# refused as before, never passed to Ransack, which would drop it and answer with every row.
#
# Personal data is refused by name (BLOCKED), whatever the model allows, so filtering cannot be used to find out a value
# that is never returned. A new sensitive column whose name BLOCKED does not catch must be added to it, or to the
# entity's `unavailable:`.
#
# @example
#   McpModelFilters.for(McpOntology["capital_commitment"])["investor_category"] # => "string"
module McpModelFilters
  BLOCKED = /(\A|_)(pan|bank|ifsc|account_number|address|birth|dob|aadhaar|aadhar|passport|phone|mobile|emails?|password|token|secret|otp|signature|json_fields|encrypted)(_|\z)/i
  # Links that lead to people's accounts, not to a business record
  BLOCKED_TARGETS = %w[User].freeze
  COLUMN_TYPES = { string: "string", text: "text", integer: "integer", decimal: "decimal", float: "decimal",
                   boolean: "boolean", date: "date", datetime: "datetime" }.freeze

  module_function

  # @param entity [McpOntology::Entity]
  # @return [Hash{String => String}] filter name => ontology type, for the signed-in user (Current.user) where it matters
  def for(entity)
    return {} unless enabled?(entity)

    related(entity).merge(own(entity)).merge(custom(entity))
  end

  # `auto_filters: false` — the lookup does not run the model's own Ransack search
  def enabled?(entity) = entity.raw.fetch("auto_filters", true) && entity.fields.any?

  def own(entity)
    attributes(entity.model_name.constantize, hidden: entity.unavailable.keys)
      .except(*entity.fields.keys, *entity.returned_only.keys)
  end

  def related(entity)
    model = entity.model_name.constantize
    searchable(model, :ransackable_associations).each_with_object({}) do |name, filters|
      target = link_target(model, name)
      next unless target

      attributes(target, hidden: hidden_on(target)).each { |attribute, type| filters["#{name}_#{attribute}"] = type }
    end.except(*entity.fields.keys, *entity.returned_only.keys, *entity.unavailable.keys)
  end

  def custom(entity)
    model = entity.model_name.constantize
    return {} unless model.include?(WithCustomField)

    model.cf_filter_names.reject { |name| BLOCKED.match?(name) || entity.fields.key?(name) }.index_with do |name|
      case model.cf_filter_field(name)[:field_type]
      when "DateField" then "date"
      when *WithCustomField::NUMERIC_FIELD_TYPES then "decimal"
      else "string"
      end
    end
  end

  # @return [Class, nil] the record a belongs_to link leads to. Never a has_many / has_one: the join can repeat rows
  #   and inflate counts and totals. Nil too for a polymorphic link or a blocked target
  def link_target(model, name)
    link = model.reflect_on_association(name.to_sym)
    return if !link&.belongs_to? || link.polymorphic? || BLOCKED_TARGETS.include?(link.klass.name)

    link.klass
  end

  # What the target's own lookup refuses stays refused through a link
  def hidden_on(model)
    McpOntology.entities.values.select { |e| e.model_name == model.name }.flat_map { |e| e.unavailable.keys }
  end

  # The model's searchable attributes that have a type we can check a value against
  def attributes(model, hidden:)
    custom_names = model.respond_to?(:cf_filter_names) ? model.cf_filter_names : []
    names = searchable(model, :ransackable_attributes) - custom_names - hidden
    names.reject { |name| BLOCKED.match?(name) || name.end_with?("_cents") }
         .index_with { |name| type_of(model, name) }.compact
  end

  # A model that declares no allowlist raises (Ransack's default): it has offered nothing
  def searchable(model, list)
    model.public_send(list).map(&:to_s).uniq
  rescue RuntimeError
    []
  end

  # @return [String, nil] nil for a computed search with no column behind it: list it in the YAML to expose it
  def type_of(model, name)
    return "money" if model.column_names.include?("#{name}_cents") && model._ransackers.key?(name)

    column = model.columns_hash[name]
    # An enum stored as a number would turn a word into 0 and match the wrong rows
    return if column.nil? || (model.defined_enums.key?(name) && column.type != :string)
    return "reference" if column.type == :integer && name.end_with?("_id")

    COLUMN_TYPES[column.type]
  end

  # Runs a lookup as this user with their company's custom-field filters registered, so Ransack knows the names the
  # validator accepts (WithCustomField reads them from Current.user)
  # @param filtering [Boolean] false for a call with no `query`: nothing to register, so no database read for it
  def as_user(user, model_name, filtering: true)
    Current.set(user:) do
      register(user, model_name.constantize) if filtering
      yield
    end
  end

  def register(user, model)
    return unless user && model.include?(WithCustomField)

    names = model.respond_to?(:custom_field_form_type_names) ? model.custom_field_form_type_names : [model.name]
    fields = FormCustomField.joins(:form_type).where(form_types: { entity_id: user.entity_id, name: names }).filterable
    model.register_cf_ransackers(user.entity_id, fields.to_a.index_by(&:name).values)
  end

  # "a, b (predicates)" lines for a tool description
  def describe(filters)
    filters.group_by { |_, type| type }.map do |type, pairs|
      "- #{type} (#{McpOntology::PREDICATES_BY_TYPE.fetch(type).join(', ')}): #{pairs.map(&:first).join(', ')}"
    end.join("\n")
  end

  # What a chat assistant adds to a tool's description for this user: their custom fields, which the class-level
  # description cannot know
  def custom_description(mcp_class, user)
    tool = mcp_class.try(:ontology)
    return unless tool&.list? && tool.queryable? && enabled?(tool.entity)

    filters = as_user(user, tool.entity.model_name) { custom(tool.entity) }
    "This company's custom fields, also filterable in `query`:\n#{describe(filters)}" if filters.any?
  end
end
