# frozen_string_literal: true

# Which client an LLM call was for and which API key paid for it, so cost can be totalled per client and key
# (LlmService.record_usage). Rows written before this stay blank.
class AddClientAndKeyToRubyLlmUsages < ActiveRecord::Migration[8.1]
  def change
    # No foreign key: usage is a log and must never block deleting an entity
    add_reference :ruby_llm_usages, :entity
    # First 12 characters of the key's SHA256 — never the key itself
    add_column :ruby_llm_usages, :api_key_fingerprint, :string, limit: 12
  end
end
