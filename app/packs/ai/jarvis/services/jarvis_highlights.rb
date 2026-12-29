# frozen_string_literal: true

# What `highlight` may ring (add-jarvis-wow D72, E429, X415). The keys per page type are in config/jarvis_highlights.yml; a key is accepted only if
# it is listed for the type of the page the session is on NOW (JarvisPageContext.current). The model never supplies a selector: the browser
# builds one from a key this class returned.
module JarvisHighlights
  NOTHING = "There's nothing called that I can point to on this page."
  FILE = Rails.root.join("config/jarvis_highlights.yml")

  module_function

  # @return [Hash{String=>Hash{String=>String}}] page type => { key => spoken label }
  def keys
    @keys ||= YAML.safe_load_file(FILE).freeze
  end

  # Every key with its page type, for the tool's description
  def description_lines
    keys.map { |type, list| "#{type}: #{list.map { |key, label| "#{key} (#{label})" }.join('; ')}" }
  end

  # @param session [JarvisSession]
  # @param key [String]
  # @return [Array(String, String)] [key, nil] to ring, or [nil, words] when it is not on this page
  def check(session, key)
    ref = JarvisPageContext.current(session)
    label = ref&.record? && keys.dig(ref.type, key.to_s)
    label ? [key.to_s, nil] : [nil, NOTHING]
  end
end
