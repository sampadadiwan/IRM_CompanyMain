# frozen_string_literal: true

# Where the route of one turn is kept: Redis, until the session's end (add-jarvis-slow-brain lld.md > Redis keys). The routes controller
# writes it; the turn report reads it and copies it onto the turn record, so the browser never decides what a turn's type was (E325).
module JarvisRoute
  module_function

  def key(session, turn_seq) = "jarvis:route:#{session.id}:#{turn_seq}"

  # @return [Hash, nil] {type:, source:, ...} or nil
  def read(session, turn_seq)
    raw = JarvisLimits.redis.get(key(session, turn_seq))
    raw && JSON.parse(raw).symbolize_keys
  rescue Redis::BaseError
    nil
  end
end
