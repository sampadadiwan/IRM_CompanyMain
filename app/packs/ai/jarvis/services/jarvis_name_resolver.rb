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
  # Words people put before a name that are no part of it: "the open-ended fund"
  FILLER = %w[the our my].freeze
  LEGAL_WORDS = { "private" => "pvt", "limited" => "ltd" }.freeze
  KINDS = { "investor" => [Investor, :investor_name, :not_portfolio_companies],
            "fund" => [Fund, :name, nil],
            "portfolio_company" => [Investor, :investor_name, :portfolio_companies] }.freeze

  # @param user [User]
  # @param kind [String] investor, fund or portfolio_company
  # @param name [String]
  # @return [Hash] { status: "one"|"several"|"none", matches: [{id:, name:, score:}], nearest: [...] }
  # @raise [ArgumentError] a blank or over-long name, with words the model can act on
  def self.call(user:, kind:, name:, page: nil)
    found = new(user, kind, name.to_s.strip, page).call
    kind == "portfolio_company" ? with_loans(user, found) : found
  end

  # A borrower is a portfolio company too, and nothing in its name says that its terms are a loan's: a draft loan was looked for among deals, papers
  # and notes, and said not to be there (Dec 28, 2026). One query, through the user's own scope: none for those who may not see loans
  def self.with_loans(user, found)
    ids = found[:matches].pluck(:id)
    counts = ids.empty? ? {} : Pundit.policy_scope!(user, Loan).where(portfolio_company_id: ids).unscope(:order).group(:portfolio_company_id).count
    return found if counts.empty?

    found.merge(matches: found[:matches].map { |match| counts[match[:id]] ? match.merge(loans_we_made_to_it: counts[match[:id]], for_its_terms: "lookup loans, about list, with its name as borrower") : match })
  end
  private_class_method :with_loans

  # @param page [Hash, nil] the session's active page scope ({ "type" => "Fund", "id" => 7 }): breaks a tie in its own favour
  def initialize(user, kind, name, page = nil)
    @user = user
    @kind = kind
    @name = name
    @page = page
    raise ArgumentError, "name is required" if name.empty?
    raise ArgumentError, "name is too long (at most #{NAME_MAX} characters)" if name.length > NAME_MAX
  end

  def call
    query = JarvisNameFold.fold(@name)
    rows = candidates(query)
    exact = exact_match(rows)
    return exact if exact

    qtokens = strict_tokens(@name)
    # "the open-ended fund": the small words are not in the name, and counted against it
    qtokens = (qtokens - FILLER).presence || qtokens
    phrase = as_a_phrase(rows, qtokens)
    return phrase if phrase

    all = rows.filter_map do |id, label|
      (score = score(query, label)) >= NEAREST ? { id:, name: label, score: score.round(2), tier: tier(qtokens, label), whole: short_words_present?(qtokens, label) } : nil
    end
    all.sort_by! { |row| [row[:tier], -row[:score], row[:name].downcase] }
    # A name missing the query's one-letter word is never a match, but may still be offered as "did you mean" when nothing matches
    scored = all.select { |row| row[:whole] }
    result = answer(scored.map { |row| row.except(:tier, :whole) }, scored)
    return result unless result[:status] == "none"

    result.merge(nearest: all.map { |row| row.except(:tier, :whole) }.sort_by { |row| [-row[:score], row[:name].downcase] }.first(3))
  end

  private

  # CFO review B3 — one name that is, once case, punctuation, spaces, "Private Limited"/"Pvt Ltd", "and"/"&", spoken numbers and Roman
  # numerals are folded, exactly the visible record's name is THAT record, however many look-alikes the fuzzy score would also list
  # ("fund one" is Fund 1, not Fund 1 and Showcase Fund I). Two exact twins still ask; the page the user is on picks between them.
  # Not the fuzzy fold: that drops "Pvt Ltd" and squeezes letters, so "S Pvt Ltd" and "SS" would be equal there.
  def exact_match(rows)
    key = strict_tokens(@name)
    same = rows.select { |_id, label| strict_tokens(label) == key }.map { |id, label| { id:, name: label, score: 1.0 } }
    return nil if same.empty?

    same = [same.find { |row| on_page?(row[:id]) }] if same.size > 1 && same.one? { |row| on_page?(row[:id]) }
    same.size == 1 ? { status: "one", matches: same, nearest: [] } : { status: "several", matches: same.first(MAX_MATCHES), nearest: [] }
  end

  # "Fund 1" at a firm called "Demo Capital 1" is Demo Capital 1 Fund I. By single words the firm's own 1 matched, and "Fund 1" was the
  # Open-ended Fund (spoken test, Dec 21, 2026): so a name that ends in a number is first looked for as those words together. Any fund's name
  # is, because funds are called by the end of their name ("the open-ended fund")
  def as_a_phrase(rows, qtokens)
    words = qtokens
    return unless words.size > 1 && (@kind == "fund" || words.last.match?(/\A\d+\z/))

    found = rows.select { |_id, label| strict_tokens(label).each_cons(words.size).include?(words) }.map { |id, label| { id:, name: label, score: 1.0 } }
    return if found.empty?

    others = []
    if found.size > 1
      # The page the user is on picks first; else the fund that is called just that
      picked = found.find { |row| on_page?(row[:id]) } if found.one? { |row| on_page?(row[:id]) }
      picked ||= called_just_that(found, words)
      if picked
        others = found - [picked]
        found = [picked]
      end
    end
    { status: found.one? ? "one" : "several", matches: found.sort_by { |row| row[:name].downcase }.first(MAX_MATCHES), nearest: others.first(3) }
  end

  # "Fund I" is Larkspur Capital Fund I, not Larkspur Capital Credit Fund I: every other fund has all the words of its name and more, so nobody would
  # call one of those just "Fund I". The rest go under nearest. With "Alpha Fund I" and "Beta Fund I" neither name holds the other: still several
  def called_just_that(found, words)
    beside = found.index_with { |row| strict_tokens(row[:name]) - words }
    shortest, own = beside.min_by { |_row, rest| rest.size }
    shortest if own.any? && beside.except(shortest).values.all? { |rest| rest.size > own.size && (own - rest).empty? }
  end

  def on_page?(id)
    @page.is_a?(Hash) && @page["type"].to_s == KINDS.fetch(@kind).first.name && @page["id"].to_i == id.to_i
  end

  def strict_tokens(text)
    text.to_s.unicode_normalize(:nfkd).gsub(/\p{Mn}/, "").gsub("&", " and ").split(/[^[:alnum:]]+/).compact_blank.map do |word|
      lower = word.downcase
      # A Roman numeral is a numeral only as a whole word, and a lone lower-case letter ("i", "x") is just a letter
      number = JarvisNameFold::ROMAN[word.upcase] if word == word.upcase || word.length > 1
      LEGAL_WORDS.fetch(lower) { JarvisNameFold::WORDS[lower]&.to_s || number&.to_s || lower }
    end
  end

  # A one- or two-letter word of the query ("A", "S") is a whole word of the name, never a piece of another word
  def short_words_present?(qtokens, label)
    shorts = qtokens.select { |token| token.length <= 2 && !token.match?(/\d/) && JarvisNameFold::TITLES.exclude?(token) }
    shorts.empty? || (shorts - strict_tokens(label)).empty?
  end

  # 0 the name starts with the query's words, 1 it holds them as whole words, 2 only a look-alike
  def tier(qtokens, label)
    tokens = strict_tokens(label)
    return 0 if tokens.first(qtokens.size) == qtokens
    return 1 if (qtokens - tokens).empty?

    2
  end

  def answer(scored, tiered = nil)
    # ranking: starts-with whole word > contains whole word; one such name and no other that is as good is the answer
    good = (tiered || []).select { |row| row[:tier] < 2 && row[:score] >= SEVERAL }
    return { status: "one", matches: [scored.first], nearest: [] } if good.one? && tiered.first.equal?(good.first)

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
