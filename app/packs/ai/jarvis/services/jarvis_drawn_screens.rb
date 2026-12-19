# frozen_string_literal: true

# The arguments of every table, chart and tiles Jarvis drew in a sitting, so build_deck can copy "these last few" without the model
# repeating them (owner, 2026-12-19: Gemini called build_deck with `args: {}` for each slide and the deck was refused).
#
# Kept in one Redis hash per session (jarvis:drawn:<sid>), for the session's lifetime, two fields per draw:
#   "<lookup call_ref>|<show>" => the arguments (show is table, chart or tiles), the newest draw wins
#   "<screen tool call_ref>"   => { "call_ref" => the lookup, "show" =>, "args" => } so a slide that names the screen, not the lookup, works
# and, in a list beside it (jarvis:drawn:<sid>:order), the screen call_refs in the order they were drawn, so "an IC deck" with no picks
# copies the whole sitting (owner, Dec 19, 2026: "it creates the IC note only for the last chart, not for the entire session").
# Only what the server already accepted and drew is remembered; the deck still redraws from the result cache (nothing typed by the model).
module JarvisDrawnScreens
  module_function

  # @param session [JarvisSession]
  # @param screen_ref [String] the call_ref of the show_table / show_chart / show_kpis call itself
  # @param show [String] table, chart or tiles
  # @param lookup_refs [Array<String>] the lookups it drew from (one for a table or chart; one per tile)
  # @param args [Hash] the arguments it was drawn with
  def remember(session, screen_ref:, show:, lookup_refs:, args:)
    key = key(session)
    clean = args.to_h.stringify_keys.except("call_ref")
    fields = lookup_refs.compact_blank.to_h { |ref| ["#{ref}|#{show}", clean.to_json] }
    fields[screen_ref] = { "call_ref" => lookup_refs.first, "show" => show, "args" => clean }.to_json if screen_ref.present?
    return if fields.empty?

    ttl = [(session.expires_at - Time.current).ceil, 1].max
    redis = JarvisLimits.redis
    redis.multi do |tx|
      tx.hset(key, fields)
      tx.expire(key, ttl)
      if screen_ref.present?
        tx.rpush(order_key(session), screen_ref)
        tx.expire(order_key(session), ttl)
      end
    end
  rescue Redis::BaseError => e
    # A convenience for the deck: losing it must never cost the user their answer
    Rails.logger.warn("[JarvisDrawnScreens] remember skipped session=#{session.id}: #{e.class} #{e.message}")
  end

  # @return [Hash, nil] { "call_ref", "show", "args" } for a slide that named a screen tool call, nil otherwise
  def screen(session, ref)
    raw = JarvisLimits.redis.hget(key(session), ref.to_s)
    raw && JSON.parse(raw)
  rescue Redis::BaseError, JSON::ParserError
    nil
  end

  # @return [Hash, nil] the arguments the lookup was last drawn with as that kind of screen
  def args_for(session, lookup_ref, show)
    raw = JarvisLimits.redis.hget(key(session), "#{lookup_ref}|#{show}")
    raw && JSON.parse(raw)
  rescue Redis::BaseError, JSON::ParserError
    nil
  end

  # Every answer drawn in the sitting, oldest first, as slides that name their screen. A lookup drawn again the same way (a table
  # retitled, a chart redrawn) is one slide, at the place of its last draw, with its newest arguments.
  # @return [Array<Hash>] [{ "call_ref" => screen call_ref, "show" =>, "args" => {} }]
  def in_order(session)
    refs = JarvisLimits.redis.lrange(order_key(session), 0, -1)
    drawn = refs.filter_map { |ref| (entry = screen(session, ref)) && [ref, entry] }
    drawn.reverse.uniq { |_ref, entry| [entry["call_ref"], entry["show"]] }.reverse
         .map { |ref, entry| { "call_ref" => ref, "show" => entry["show"], "args" => {} } }
  rescue Redis::BaseError
    []
  end

  def key(session) = "jarvis:drawn:#{session.id}"
  def order_key(session) = "jarvis:drawn:#{session.id}:order"
end
