# frozen_string_literal: true

# Sorts a question into A (a lookup), B (how do I) or C (why / explain) on the server (add-jarvis-slow-brain D31, ②). Rules first:
# the cue lists of config/jarvis_router.yml, C before B. A question with no cue and more than twelve words goes to one fast-model
# call (JarvisRouteClassifier, 2 s); anything else is A. Deterministic, so it can be scored on the gold set and explained on the
# activity screen (`source`). The type is never read from the browser (X305).
#
#   JarvisRouter.call(text: "Why is Kotak's fee different?", entity: firm)  # => Route(type: "C", source: "rules", playbook: nil)
module JarvisRouter
  CONFIG = Rails.root.join("app/packs/ai/jarvis/config/jarvis_router.yml")
  MAX_LENGTH = SupportAssistantLimits::MAX_QUESTION_LENGTH
  BLANK = "Question is blank"
  TOO_LONG = SupportAssistantLimits::TOO_LONG

  # source: rules / classifier / fallback / user
  Route = Struct.new(:type, :source, :playbook, keyword_init: true) do
    def deep? = type == "C"
  end

  module_function

  # @param text [String] the question
  # @param entity [Entity, nil] the firm, for the classifier's model (nil: no classifier call)
  # @param page_ref [#type, nil] the page the user is on (a SupportAssistantPageRef, already checked as the user)
  # @param resolved_types [Array<String>] record types resolved earlier this turn (JarvisLookup rows)
  # @param dig [Boolean] the user asked to dig deeper (the button, or deep_answer): C, source user
  # @param classifier [#call, nil] stands in for the model call (the offline gold score); nil: JarvisRouteClassifier
  # @return [Route]
  def call(text:, entity: nil, page_ref: nil, resolved_types: [], dig: false, classifier: nil)
    text = text.to_s.squish
    return route("C", "user", text, page_ref, resolved_types) if dig

    type, source = classify(text, entity, classifier)
    route(type, source, text, page_ref, resolved_types)
  end

  # @return [String, nil] why the text cannot be routed (blank, too long), else nil
  def refusal(text)
    squished = text.to_s.squish
    return BLANK if squished.empty?

    TOO_LONG if text.to_s.length > MAX_LENGTH
  end

  def classify(text, entity, classifier)
    return %w[C rules] if cue?(text, config.dig("cues", "C")) || explain?(text)
    return %w[B rules] if cue?(text, config.dig("cues", "B"))
    return %w[A rules] if text.split.size <= config.fetch("classifier_min_words")

    guess = classifier ? classifier.call(text) : (entity && JarvisRouteClassifier.call(text: text, entity: entity))
    guess ? [guess, "classifier"] : %w[A fallback]
  end

  # Only a C question has a checklist (D39); the page's record or one resolved this turn must be of the checklist's type
  def route(type, source, text, page_ref, resolved_types)
    Route.new(type: type, source: source, playbook: type == "C" ? playbook_for(text, page_ref, resolved_types) : nil)
  end

  def playbook_for(text, page_ref, resolved_types)
    types = [page_ref&.type, *resolved_types].compact.map(&:to_s)
    return nil if types.empty?

    config.fetch("playbooks").find { |_name, spec| cue?(text, spec["cues"]) && spec["record_types"].intersect?(types) }&.first
  end

  def explain?(text)
    config.fetch("explain_patterns").any? { |pattern| text.match?(/#{pattern}/i) }
  end

  def cue?(text, cues)
    normal = text.tr("’", "'").downcase
    Array(cues).any? do |cue|
      cue.ascii_only? ? normal.match?(/(?<![[:alnum:]])#{Regexp.escape(cue.downcase)}(?![[:alnum:]])/) : normal.include?(cue)
    end
  end

  def config = (@config ||= YAML.safe_load_file(CONFIG))
end
