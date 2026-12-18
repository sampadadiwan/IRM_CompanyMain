# frozen_string_literal: true

# The checklists of config/jarvis_playbooks.yml, loaded and checked (add-jarvis-slow-brain D39).
#
# Everything a step can name is checked when the app boots (config/initializers/jarvis_playbooks.rb): the tool must be a real MCP
# tool, every argument must be one that tool takes, every required argument must be given, and an argument template may only read an
# attribute JarvisPlaybookRecord lists for the checklist's record type (X317). So the YAML can never make Rails call something the
# MCP server does not offer, nor read a column nobody listed: the model is not involved in any of it.
class JarvisPlaybook
  CONFIG = Rails.root.join("app/packs/ai/jarvis/config/jarvis_playbooks.yml")
  # Arguments that are not read off the record
  DAYS_AGO = /\Adays_ago\.(\d{1,3})\z/
  RECORD_TEMPLATE = /\Arecord\.([a-z_]+)\z/

  class Invalid < ArgumentError; end

  Step = Struct.new(:tool, :label, :args, keyword_init: true)
  attr_reader :name, :label, :record_type, :sources, :steps, :verdicts

  # @return [Hash{String => JarvisPlaybook}]
  def self.all = (@all ||= build_all(YAML.safe_load_file(CONFIG)))

  # @raise [KeyError] for a name that is not in the file
  def self.fetch(name) = all.fetch(name.to_s)

  # @param config [Hash] the file's content (a test passes its own)
  # @return [Hash{String => JarvisPlaybook}]
  # @raise [Invalid] "unknown tool in jarvis_playbooks.yml: foo" and its kin
  def self.build_all(config)
    config.to_h { |name, spec| [name, new(name, spec)] }
  end

  # Boot check: the file itself, and that the router only ever names checklists this file has
  def self.validate!
    named = YAML.safe_load_file(JarvisRouter::CONFIG).fetch("playbooks").keys
    missing = named - all.keys
    raise Invalid, "jarvis_router.yml names a checklist jarvis_playbooks.yml does not have: #{missing.join(', ')}" if missing.any?

    all
  end

  def initialize(name, spec)
    @name = name.to_s
    @label = spec.fetch("label")
    @record_type = spec.dig("record", "type")
    @sources = Array(spec.dig("record", "from")).map(&:to_s)
    @steps = Array(spec["steps"]).map { |step| build_step(step) }
    @verdicts = Array(spec["verdicts"]).map(&:to_s)
    raise Invalid, "#{@name}: no steps" if @steps.empty?
    raise Invalid, "#{@name}: no verdicts" if @verdicts.empty?
    raise Invalid, "#{@name}: unknown record type #{@record_type}" unless JarvisPlaybookRecord::ATTRIBUTES.key?(@record_type)
    raise Invalid, "#{@name}: unknown record source #{(@sources - JarvisPlaybookRecord::SOURCES).join(', ')}" unless (@sources - JarvisPlaybookRecord::SOURCES).empty?
  end

  # @param verdict [String]
  # @return [String, nil] the verdict as the list spells it, or nil when it is not on the list
  def verdict_named(verdict)
    key = verdict.to_s.delete("*").squish.delete_suffix(".").downcase
    verdicts.find { |allowed| allowed.downcase == key }
  end

  # @param record [JarvisPlaybookRecord::Found]
  # @param step [Step]
  # @return [Hash, nil] the arguments for the call; nil when a template has no value for this record (the step is then skipped)
  def arguments_for(step, record)
    args = {}
    step.args.each do |key, template|
      value = fill(template, record)
      return nil if value.nil? || (value.is_a?(Array) && value.any?(&:nil?))

      args[key.to_sym] = value
    end
    args
  end

  private

  def build_step(spec)
    tool = spec.fetch("tool")
    raise Invalid, "unknown tool in jarvis_playbooks.yml: #{tool}" unless McpToolRegistry.find(tool) && McpOntology.tools[tool]

    ontology = McpOntology.tools[tool]
    args = spec["args"].to_h.transform_keys(&:to_s)
    # A list tool also takes the filters every list takes (query, sort, limit)
    unknown = args.keys - ontology.param_names - (ontology.list? ? %w[query sort limit] : [])
    raise Invalid, "#{@name}: #{tool} takes no argument #{unknown.join(', ')}" if unknown.any?

    missing = ontology.required_params - args.keys
    raise Invalid, "#{@name}: #{tool} needs #{missing.join(', ')}" if missing.any?

    args.each_value { |template| check_template(template) }
    Step.new(tool: tool, label: spec.fetch("label"), args: args)
  end

  # record.<attribute> may read only what the record type lists; nothing else is a template
  def check_template(template)
    return Array(template).each { |item| check_template(item) } if template.is_a?(Array)
    return unless template.is_a?(String) && (match = RECORD_TEMPLATE.match(template))

    allowed = JarvisPlaybookRecord::ATTRIBUTES.fetch(record_type, [])
    raise Invalid, "#{@name}: record.#{match[1]} is not an attribute of #{record_type}" unless allowed.include?(match[1])
  end

  def fill(template, record)
    case template
    when Array then template.map { |item| fill(item, record) }
    when "today" then Date.current.iso8601
    when DAYS_AGO then Date.current.ago(Regexp.last_match(1).to_i.days).to_date.iso8601
    when RECORD_TEMPLATE then record.attributes[Regexp.last_match(1)]
    else template
    end
  end
end
