# frozen_string_literal: true

require "digest"

# What a person looked at when they reviewed a draft, as one SHA-256 (add-jarvis-outbox D28). The fingerprint covers the kind, the
# record, the investor, the contacts who would be emailed (id and address), the template and when it last changed, the quoted
# figures as text, and the note. Recomputed at confirm and again at send: if it differs, something the person did not see has
# changed, so the draft goes back to Pending and nothing is sent for it.
#
# Canonical JSON with sorted keys, so the same facts always give the same hash (H205). Money is a two-decimal STRING (no float
# drift); dates are ISO; times are UTC ISO-8601.
#
# @see openspec/changes/add-jarvis-outbox/lld.md (Algorithms > Fingerprint), business-rules.md H205
module AgentOutboxFingerprint
  module_function

  # @param message [AgentOutboxMessage]
  # @return [String] hex SHA-256
  def for(message)
    batch([message]).fetch(message.id)
  end

  # @param messages [Array<AgentOutboxMessage>] any mix of kinds; each kind's inputs are read in a handful of queries
  # @param records [Hash, nil] message id => already loaded record, to skip a reload
  # @return [Hash{Integer => String}] message id => hex
  def batch(messages, records: nil)
    messages.group_by(&:kind).each_with_object({}) do |(kind_key, group), out|
      kind = AgentOutboxKinds.fetch(kind_key)
      loaded = records ? group.filter_map { |m| records[m.id] } : kind.record_class.where(id: group.map(&:record_id)).to_a
      kind.preload(loaded)
      inputs = kind.fingerprint_inputs(loaded)
      by_record = loaded.index_by(&:id)
      group.each do |message|
        record = by_record[message.record_id]
        out[message.id] = digest(message, inputs[record&.id] || {})
      end
    end
  end

  def digest(message, inputs)
    canonical = { "kind" => message.kind, "record" => [message.record_type, message.record_id], "investor" => message.investor_id,
                  "note" => message.note.to_s, "inputs" => inputs }
    Digest::SHA256.hexdigest(JSON.generate(deep_sort(canonical)))
  end

  def deep_sort(value)
    case value
    when Hash then value.sort_by { |k, _| k.to_s }.to_h { |k, v| [k.to_s, deep_sort(v)] }
    when Array then value.map { |v| deep_sort(v) }
    else value
    end
  end
end
