# frozen_string_literal: true

# Replaces the personal details in a support user's question with the ids of the client's records they
# belong to, before the question is sent to the AI: "Why did Anil Mehta's PAN check fail?" becomes
# "Why did KYC #501's PAN check fail?".
#
# @see openspec/changes/support-console-no-pii/design.md (card ② Question cleaning)
class SupportConsoleQuestionCleaner
  # text: what the AI gets. replacements: [{ "from" => "Anil Mehta", "to" => "KYC #501" }]
  Result = Data.define(:text, :replacements)
  # A record a detail belongs to. investor_id ties a KYC or investor access to its investor.
  Match = Data.define(:label, :id, :investor_id)

  MAX_IDS = 5
  MAX_NAME_WORDS = 8
  # As support_console/machine/lib/last_check.js reads names.
  WORD = /[\p{L}\p{M}\p{N}]+/
  # A long number that is nobody's account is an amount or a payment reference: troubleshooting needs it.
  ONLY_WHEN_KNOWN = %w[bank].freeze
  # Aadhaar's check digit (Verhoeff): how a digit is shuffled for each position.
  SHUFFLE = [1, 5, 7, 6, 2, 8, 3, 0, 9, 4].freeze

  # @param entity [Entity] the conversation's client
  # @param text [String] the question as typed
  # @return [Result]
  def self.call(entity, text)
    new(entity).call(text)
  end

  def initialize(entity)
    @entity = entity
    @people = Hash.new { |hash, key| hash[key] = [] }
    load_people
  end

  # @param text [String]
  # @return [Result]
  def call(text)
    @replacements = []
    cleaned = SupportConsolePersonalFields.current.detectors.reduce(text) do |current, (kind, pattern)|
      current.gsub(pattern) { |value| replace_value(kind, value) }
    end
    Result.new(text: replace_names(cleaned), replacements: @replacements.uniq)
  end

  private

  # One query per kind of record, whatever the question holds (E50).
  def load_people
    second_names = []
    InvestorKyc.where(entity_id: @entity.id).pluck(:id, :investor_id, :full_name, :investor_name, :PAN, :bank_account_number).each do |id, investor_id, name, investor_name, pan, bank|
      match = Match.new("KYC", id, investor_id)
      add(match, name: name.presence || investor_name, pan: pan, bank: bank)
      second_names << [match, investor_name]
    end
    Investor.not_portfolio_companies.where(entity_id: @entity.id).pluck(:id, :investor_name, :pan, :primary_email).each do |id, name, pan, email|
      add(Match.new("Investor", id, id), name: name, pan: pan, email: email)
    end
    InvestorAccess.where(entity_id: @entity.id).pluck(:id, :investor_id, :first_name, :last_name, :email, :phone).each do |id, investor_id, first, last, email, phone|
      add(Match.new("Investor access", id, investor_id), name: "#{first} #{last}", email: email, phone: phone)
    end
    User.where(entity_id: @entity.id).pluck(:id, :first_name, :last_name, :email, :phone).each do |id, first, last, email, phone|
      add(Match.new("User", id, nil), name: "#{first} #{last}", email: email, phone: phone)
    end
    # E81 — a KYC's investor_name is usually its investor's, already known: it only counts when nothing else has it.
    second_names.reject { |_match, name| @people.key?(["name", name_key(name)]) }.each { |match, name| add(match, name: name) }
    # E69 — the client and its funds are not people, even when they are also investors.
    [@entity.name, *Fund.where(entity_id: @entity.id).pluck(:name)].each { |name| @people.delete(["name", name_key(name)]) }
  end

  def add(match, values)
    values.each do |kind, value|
      key = kind == :name ? name_key(value) : tidy(kind.to_s, value)
      @people[[kind.to_s, key]] << match if key.present?
    end
  end

  # @return [String] what stands in for one detected value
  def replace_value(kind, value)
    return value if kind == "aadhaar" && !aadhaar?(value)

    matches = @people.fetch([kind, tidy(kind, value)], [])
    return value if matches.empty? && ONLY_WHEN_KNOWN.include?(kind)

    record(value, matches.any? ? describe(matches) : "‹#{kind.upcase}›")
  end

  # Replaces the longest run of words that is one of the client's people, wherever it starts. One word
  # alone is never a name: it would replace ordinary words.
  def replace_names(text)
    words = []
    text.scan(WORD) { words << Regexp.last_match }
    result = +""
    from = 0
    index = 0
    while index < words.size
      run = [MAX_NAME_WORDS, words.size - index].min.downto(2).map { |size| words[index, size] }
                                                .find { |candidate| @people.key?(["name", candidate.map { |word| word[0].downcase }.join(" ")]) }
      if run
        first = run.first.begin(0)
        last = run.last.end(0)
        name = text[first...last]
        result << text[from...first] << record(name, describe(@people[["name", name_key(name)]]))
        from = last
      end
      index += run ? run.size : 1
    end
    result << text[from..]
  end

  def record(from, to)
    @replacements << { "from" => from, "to" => to }
    to
  end

  # "KYC #501", or "one of KYC #610, #611" when several records share the detail.
  def describe(matches)
    # E46 — an investor's own KYC or investor access says more than the investor: list the closest record.
    matches = matches.reject { |match| match.label != "KYC" && match.investor_id && matches.any? { |other| other.label == "KYC" && other.investor_id == match.investor_id } }
    matches = matches.reject { |match| match.label == "Investor" && matches.any? { |other| other.label == "Investor access" && other.investor_id == match.id } }
    matches = matches.uniq.first(MAX_IDS)
    ids = matches.chunk_while { |a, b| a.label == b.label }.map { |group| "#{group.first.label} #{group.map { |match| "##{match.id}" }.join(', ')}" }.join(", ")
    matches.many? ? "one of #{ids}" : ids
  end

  def name_key(name)
    key = name.to_s.scan(WORD).map(&:downcase).join(" ")
    key if key.include?(" ")
  end

  # Values typed differently but meaning the same: spaces, capitals, a phone's country code.
  def tidy(kind, value)
    case kind
    when "phone" then value.to_s.gsub(/\D/, "").last(10)
    when "bank" then value.to_s.gsub(/\D/, "")
    else value.to_s.squish.downcase
    end
  end

  # Nine in ten 12-digit numbers that are not an Aadhaar fail its check digit.
  def aadhaar?(value)
    value.gsub(/\D/, "").reverse.chars.each_with_index.reduce(0) do |check, (char, position)|
      digit = (position % 8).times.reduce(char.to_i) { |current, _| SHUFFLE[current] }
      # Multiplication in the dihedral group D5
      if check < 5
        digit < 5 ? (check + digit) % 5 : 5 + ((check + digit) % 5)
      else
        digit < 5 ? 5 + ((check - digit) % 5) : (check - digit) % 5
      end
    end.zero?
  end
end
