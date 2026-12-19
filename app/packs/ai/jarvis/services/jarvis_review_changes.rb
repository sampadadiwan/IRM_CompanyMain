# frozen_string_literal: true

# "What changed since your last review" (owner, Dec 19, 2026, from the review mocks): this review against the user's previous finished
# review of the same record (same kind and id), so a weekly review is not read again in full.
#
#   new     problems (issue or data flags) this review has that the last one did not
#   gone    problems the last one had that this one does not
#   moved   key-number tiles whose value differs ("Collected": "₹0" → "₹4.50 cr")
#
# A problem is matched by its key when the pack gives one, else by its section and its words with the figures taken out, so "3 LPs are
# past due" and "4 LPs are past due" are the same problem. Nothing to compare (the first review of the record): nil, and the card says so.
module JarvisReviewChanges
  # How far back to look for the previous review of the same record
  LOOK_BACK = 30
  LISTED = 5
  PROBLEMS = %w[issue data].freeze

  module_function

  # @param run [JarvisDeepRun] the run being finished (not saved yet with this review)
  # @param review [Hash] the review about to be stored
  # @return [Hash, nil] since (date), new, gone, moved; nil when there is no earlier review of this record
  def call(run, review)
    previous = previous_review(run, review)
    return nil unless previous

    before = problems(previous)
    now = problems(review)
    { "since" => previous["as_of"], "new" => now.except(*before.keys).values.first(LISTED), "gone" => before.except(*now.keys).values.first(LISTED),
      "moved" => moved(previous, review) }
  end

  def previous_review(run, review)
    JarvisDeepRun.where(user_id: run.user_id, entity_id: run.entity_id, profile: "review", status: "done").where(id: ...run.id)
                 .order(id: :desc).limit(LOOK_BACK).select(:id, :key_figures, :profile).each do |earlier|
      found = earlier.review
      return found if found && found["kind"] == review["kind"] && found["id"].to_s == review["id"].to_s
    end
    nil
  end

  # @return [Hash{String => String}] signature => the flag's words
  def problems(review)
    Array(review["flags"]).select { |flag| PROBLEMS.include?(kind_of(flag)) }.to_h { |flag| [signature(flag), flag["text"].to_s] }
  end

  # Old reviews have no kind: anything above info was an issue
  def kind_of(flag) = flag["kind"] || (flag["severity"] == "info" ? "info" : "issue")

  def signature(flag)
    flag["key"].presence || "#{flag['section']}|#{flag['text'].to_s.gsub(/[\d.,]+/, '#').squish}"
  end

  def moved(previous, review)
    before = Array(previous.dig("layout", "tiles")).to_h { |tile| [tile["label"], tile["value"]] }
    Array(review.dig("layout", "tiles")).filter_map do |tile|
      was = before[tile["label"]]
      { "label" => tile["label"], "from" => was, "to" => tile["value"] } if was && was != tile["value"]
    end
  end
end
