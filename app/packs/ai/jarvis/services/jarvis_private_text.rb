# frozen_string_literal: true

# Email addresses never reach Jarvis's models. Every lookup result passes through here on its way out (JarvisToolRunner#call for the
# conversation, JarvisCallRefs for a deep dive), so an address inside a note, a bounce reason or a new lookup is covered too.
# So is the network address a deletion came from (list_deleted_documents): it says where a colleague was, and stays on screen only.
# Only what the model is given changes: the rows a table on screen is drawn from keep what the user's own access allows.
module JarvisPrivateText
  HIDDEN = "[email address hidden]"
  # In JSON text an address can follow an escape ("\\nasha@..."): the escape is kept, or its letter would go with the address
  EMAIL = /(?<escape>\\(?:u\h{4}|[nrtbf]))?(?<address>[\w.+%'-]+@[a-z\d](?:[a-z\d.-]*[a-z\d])?\.[a-z]{2,})/i

  NETWORK = "ip_address"
  # The same column inside a lookup's JSON text (a deep dive is given text, not rows)
  NETWORK_JSON = /,"ip_address":(?:"[^"]*"|null)|"ip_address":(?:"[^"]*"|null),?/

  module_function

  # @param value [Object] a lookup's answer: text (JSON or words), a hash or a list
  # @return [Object] the same, with every address replaced at any depth; anything else is returned as it is
  def without_addresses(value)
    case value
    when String then value.gsub(NETWORK_JSON, "").gsub(EMAIL) { |found| hidden(found) }
    when Hash then value.reject { |key, _| key.to_s == NETWORK }.transform_values { |inner| without_addresses(inner) }
    when Array then value.map { |inner| without_addresses(inner) }
    else value
    end
  end

  # What stands in an address's place, with the escape that came before it
  def hidden(found)
    match = EMAIL.match(found)
    ours?(match[:address]) ? found : "#{match[:escape]}#{HIDDEN}"
  end

  # CapHive's own support address is in the user guides, and is meant to be given out
  def ours?(address) = address.casecmp?(ENV.fetch("SUPPORT_EMAIL", "support@caphive.com"))
end
