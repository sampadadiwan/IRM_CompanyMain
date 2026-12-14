# Which merge data a template is filled with for one record type, for the Template Check's record check
# (openspec/changes/add-sablon-template-check, card ⑦). Each generator registers the same builder it merges
# with (config/initializers/template_context_registry.rb), so the record check reads exactly the names and
# values generation would - never a second, drifting copy.
module TemplateContextRegistry
  # The record check covers the whole history: statements generated for a period read a part of it
  FROM = Date.new(1900, 1, 1)

  @builders = {}

  module_function

  # Registers the builder for a record type ("CapitalCommitment"). Raises on a second registration, so two
  # packs cannot silently disagree about one type.
  def register(type_name, &builder)
    raise ArgumentError, "#{type_name} is already registered" if builders.key?(type_name.to_s)

    builders[type_name.to_s] = builder
  end

  # The record types a record check is available for (E45: others are not)
  def types
    builders.keys
  end

  def registered?(type_name)
    builders.key?(type_name.to_s)
  end

  # The registered type a record is looked up by: its base class, so an IndividualKyc or NonIndividualKyc
  # (single-table subclasses) reads as InvestorKyc (E44)
  def type_name_for(record)
    klass = record.class
    (klass.respond_to?(:base_class) ? klass.base_class : klass).name
  end

  # The registered type a client-given type name stands for (E44): itself, or the registered base class of a
  # single-table subclass ("IndividualKyc" → "InvestorKyc"). Only the registered names are turned into classes,
  # never the given one; nil when it is neither.
  def registered_type_for(type_name)
    name = type_name.to_s
    return name if registered?(name)

    types.find { |type| type.constantize.descendants.any? { |klass| klass.name == name } }
  end

  # The merge data for one record, or nil when its type is not registered
  def context_for(record)
    builder = builders[type_name_for(record)]
    builder&.call(record)
  end

  def builders
    @builders
  end

  # Development reloads: the initializer registers again on the fresh module
  def reset!
    @builders = {}
  end
end
