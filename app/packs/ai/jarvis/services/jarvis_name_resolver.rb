# frozen_string_literal: true

# Turns a name as SPOKEN into the record the user may see (design D16): "Bhawna Shah" finds Bhavna Shah. Candidates come only
# through the user's Pundit scope, so a name the user cannot see is never matched, offered as nearest, or even scored.
#
# @see openspec/changes/add-jarvis-console/lld.md (Algorithms "Name fold", "Name score")
class JarvisNameResolver
  ONE = 0.90 # at or above this, and clear of the runner-up, the name is that record
  GAP = 0.05 # how far ahead of the runner-up a single match must be
  SEVERAL = 0.75 # at or above this a record is offered as one of several
  NEAREST = 0.60 # at or above this a record is offered as "did you mean" when nothing is close
  RELATIVE = 0.15 # and within this of the best, so a weak look-alike is not listed beside two real matches
  MAX_CANDIDATES = 20_000
  PREFILTER_LIMIT = 2_000
  NAME_MAX = 100
  MAX_MATCHES = 5
  # A name that differs in its number ("Fund Q" against "Fund II") looks very close to the string metric, but is a different record
  NUMBER_PENALTY = 0.7
  KINDS = { "investor" => [Investor, :investor_name, :not_portfolio_companies],
            "fund" => [Fund, :name, nil],
            "portfolio_company" => [Investor, :investor_name, :portfolio_companies] }.freeze

  # @param user [User]
  # @param kind [String] investor, fund or portfolio_company
  # @param name [String]
  # @return [Hash] { status: "one"|"several"|"none", matches: [{id:, name:, score:}], nearest: [...] }
  # @raise [ArgumentError] a blank or over-long name, with words the model can act on
  def self.call(user:, kind:, name:)
    new(user, kind, name.to_s.strip).call
  end

  def initialize(user, kind, name)
    @user = user
    @kind = kind
    @name = name
    raise ArgumentError, "name is required" if name.empty?
    raise ArgumentError, "name is too long (at most #{NAME_MAX} characters)" if name.length > NAME_MAX
  end

  def call
    query = JarvisNameFold.fold(@name)
    scored = candidates(query).filter_map { |id, label| (score = score(query, label)) >= NEAREST ? { id:, name: label, score: score.round(2) } : nil }
    scored.sort_by! { |row| [-row[:score], row[:name].downcase] }
    answer(scored)
  end

  private

  def answer(scored)
    top, second = scored.first(2)
    return { status: "one", matches: [top], nearest: [] } if top && top[:score] >= ONE && (second.nil? || top[:score] - second[:score] >= GAP)

    close = scored.select { |row| row[:score] >= SEVERAL && row[:score] >= scored.first[:score] - RELATIVE }
    return { status: "several", matches: close.first(MAX_MATCHES), nearest: [] } if close.any?

    { status: "none", matches: [], nearest: scored.first(3) }
  end

  # One query for the visible names; a firm over the cap is narrowed by the first letters before scoring
  def candidates(query)
    model, column, narrowing = KINDS.fetch(@kind)
    base = Pundit.policy_scope!(@user, model)
    base = base.public_send(narrowing) if narrowing
    rows = base.limit(MAX_CANDIDATES + 1).pluck(:id, column)
    return rows if rows.size <= MAX_CANDIDATES

    start = query[0, 2].to_s
    base.where("#{model.connection.quote_column_name(column)} LIKE ?", "#{ActiveRecord::Base.sanitize_sql_like(start)}%").limit(PREFILTER_LIMIT).pluck(:id, column)
  end

  def score(query, label)
    folded = fold_of(label)
    whole = DidYouMean::JaroWinkler.distance(query, folded)
    return 1.0 if query == folded

    best = [whole, token_score(query, folded)].max
    digits(query) == digits(folded) ? best : best * NUMBER_PENALTY
  end

  # The mean over the query's words of the best match among the name's words
  def token_score(query, folded)
    name_tokens = folded.split
    words = query.split
    return 0.0 if words.empty? || name_tokens.empty?

    words.sum { |word| name_tokens.map { |other| DidYouMean::JaroWinkler.distance(word, other) }.max } / words.size
  end

  def digits(text) = text.scan(/\d+/)

  # Folded once per name for this request
  def fold_of(label)
    @folded ||= {}
    @folded[label] ||= JarvisNameFold.fold(label)
  end
end
