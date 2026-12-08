# The record check: how a template's fields come out for ONE record, without generating anything
# (openspec/changes/add-sablon-template-check, card ⑦). Worked examples H12, E43–E45, X11.
#
# It reads the record's merge data from the generator that fills its templates (TemplateContextRegistry)
# and evaluates each field the way Sablon 0.4.3 does (Sablon::Expression::LookupOrMethodCall: a hash
# lookup or `public_send` per dotted segment, only when the receiver responds; Statement::Condition#truthy?).
# It reports, per field, only:
# - a condition: Yes / No (H12: "compare_ubo_no_gteq_3" No for Delta LLP);
# - a value field: whether it exists on the record (E43: a name the record does not have prints blank);
# - a loop: whether it is a list;
# - a field that raised, or tried to write, as "could not be evaluated" (X11).
# Never a value: the answer may name the field, not the investor's data.
#
# Everything runs inside ActiveRecord::Base.while_preventing_writes, as generation's own render does, so a
# field like «=capital_commitment.touch» cannot change the record (X11).
class TemplateRecordCheck
  CONDITION = /\A([^ ]+):(?:if|els[iI]f)(?:\(([^)]+)\))?\z/
  LOOP = /\A([^ ]+):each\(([^ ]+)\)\z/

  Result = Struct.new(:available, :record_type, :conditions, :missing, :not_lists, :not_evaluated, :message,
                      keyword_init: true) do
    def available?
      available
    end

    # What the Support Assistant's lookup returns: field names and Yes/No only
    def as_json(*)
      return { "available" => false, "message" => message } unless available?

      { "available" => true, "record_type" => record_type, "conditions" => conditions, "missing" => missing,
        "not_lists" => not_lists, "not_evaluated" => not_evaluated }
    end
  end

  def self.call(reading, record:)
    new(reading, record).call
  end

  def initialize(reading, record)
    @reading = reading
    @record = record
  end

  def call
    # E44 — the base class: a KYC is an IndividualKyc or NonIndividualKyc, registered as InvestorKyc
    type = TemplateContextRegistry.type_name_for(@record)
    # E45 — only the record types whose generator registered its merge data
    unless TemplateContextRegistry.registered?(type)
      return Result.new(available: false, record_type: type,
                        message: "A record check is not available for #{type.underscore.humanize.downcase} records; " \
                                 "it works for #{TemplateContextRegistry.types.map { |t| t.underscore.humanize.downcase }.to_sentence}.")
    end

    @conditions = []
    @missing = []
    @not_lists = []
    @not_evaluated = []
    ActiveRecord::Base.while_preventing_writes do
      # Sablon reads the context with string keys (Sablon::Context.transform_hash)
      @context = TemplateContextRegistry.context_for(@record).to_h.transform_keys(&:to_s)
      evaluate_fields
    end
    Result.new(available: true, record_type: type, conditions: @conditions, missing: @missing, not_lists: @not_lists,
               not_evaluated: @not_evaluated)
  rescue StandardError => e
    # The merge data itself could not be built (the generator would fail the same way)
    Rails.logger.warn { "[TemplateRecordCheck] #{type} #{@record&.id}: #{e.class}: #{e.message}" }
    Result.new(available: false, record_type: type, message: "This record's merge data could not be read.")
  end

  private

  def evaluate_fields
    checker = SablonTemplateCheck.new(nil)
    # Fields that read a loop's item («=r.amount» inside «rows:each(r)») have no value outside the loop
    loop_items = @reading.valid_fields.filter_map { |f| f.expression.delete_prefix("=").match(LOOP)&.[](2) }.to_set
    seen = Set.new

    @reading.valid_fields.each do |field|
      classified = checker.classify(field.expression)
      expression = classified.expression
      # One answer per expression, however often the template uses it
      next unless seen.add?([classified.kind, expression])
      next if loop_items.include?(expression.split(".").first)

      case classified.kind
      when :value, :bare then check_value(expression)
      when :if, :elsif then check_condition(expression)
      when :each then check_loop(expression)
      end
    end
  end

  # E43 — a value field the record does not have prints blank
  def check_value(expression)
    outcome, _value = lookup(expression)
    @missing << { "field" => expression, "note" => "does not exist on this record — prints blank" } if outcome == :missing
  rescue StandardError => e
    not_evaluated(expression, e)
  end

  # H12 — Yes / No as the engine decides it
  def check_condition(expression)
    path, predicate = expression.match(CONDITION).captures
    outcome, value = lookup(path)
    if outcome == :missing
      @missing << { "field" => expression, "note" => "does not exist on this record — the section is hidden" }
      return
    end

    value = value.public_send(predicate) if predicate
    @conditions << { "field" => expression, "value" => truthy?(value) ? "Yes" : "No" }
  rescue StandardError => e
    not_evaluated(expression, e)
  end

  # A loop over something that is not a list fails generation (Sablon::ContextError)
  def check_loop(expression)
    path = expression.match(LOOP)[1]
    outcome, value = lookup(path)
    if outcome == :missing
      @missing << { "field" => expression, "note" => "does not exist on this record — generation fails" }
    elsif !value.nil? && !value.respond_to?(:each)
      @not_lists << { "field" => expression, "note" => "is not a list — generation fails" }
    end
  rescue StandardError => e
    not_evaluated(expression, e)
  end

  # Sablon's lookup: [:ok, value] or [:missing, nil] when a receiver does not have the next name. A nil
  # receiver ends the chain with nil, as in Sablon (blank, not missing).
  def lookup(path)
    first, *rest = path.split(".")
    return [:missing, nil] unless @context.key?(first)

    value = @context[first]
    rest.each do |name|
      return [:ok, nil] if value.nil?

      if value.is_a?(Hash)
        return [:missing, nil] unless value.key?(name)

        value = value[name]
      else
        return [:missing, nil] unless value.respond_to?(name)

        value = value.public_send(name)
      end
    end
    [:ok, value]
  end

  # Sablon::Statement::Condition#truthy?
  def truthy?(value)
    return !value.empty? if value.is_a?(Array)

    value ? true : false
  end

  # X11 — a field that raised (a write prevented, a missing record) is reported, never retried
  def not_evaluated(expression, error)
    Rails.logger.info { "[TemplateRecordCheck] #{expression}: #{error.class}" }
    @not_evaluated << { "field" => expression, "note" => "could not be evaluated" }
  end
end
