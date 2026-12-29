# The words of a US eligibility declaration, and what each answer means (us-spv-investor-onboarding, design card ⑧).
# A firm writes the words; the meanings are CapHive's and fixed, and only they decide who may pass.
#
#   wording = DeclarationWording.new(spv_setting.declaration_terms)   # nil: CapHive's own words
#   shown   = wording.shown_to("individual")                          # exactly what a person reads, kept on each declaration
#   DeclarationWording.digest(shown)                                  # equal digests: identical wording
#
# The acknowledgement checkboxes are stored beside the words but are not part of them: they are ticked for each SPV.
# Worked examples H18, H20, E29, E38, X11, X14 — openspec/changes/us-spv-investor-onboarding/business-rules.md
class DeclarationWording
  NONE = "none".freeze
  DEFAULT_MONTHS = 12
  MONTHS = (1..60)
  TEXT_LIMIT = 1000
  STATEMENT_LIMIT = 10_000
  MAX_CHOICES = 15
  MAX_CHECKBOXES = 20

  # Lists of choices: who sees them, and the meanings a choice may have. "none" is in every list and always offered
  LISTS = {
    "individual" => %w[income joint_income net_worth professional_licence none],
    "non_individual" => %w[entity_assets all_owners_accredited regulated_institution none],
    "qp" => %w[individual_investments family_company entity_investments none]
  }.freeze
  AUDIENCES = %w[individual non_individual].freeze

  # CapHive's words, version 1; counsel must confirm them (design open question). NEVER EDIT THEM: an SPV or a declaration
  # with nothing stored means exactly these words, so a change would alter what past investors are said to have read.
  # New words need a version 2 beside them. The dollar figures are those of Rule 501(a) and section 2(a)(51)
  DEFAULT = {
    "intro" => "",
    "questions" => {
      "accredited_basis" => { "text" => "How the investor qualifies",
                              "help" => "US law lets only accredited investors into this kind of offering. Choose the one that fits best." },
      "qp_basis" => { "text" => "Qualified purchaser",
                      "help" => "A higher bar than accredited. Needed only by SPVs set up under 3(c)(7). Leave as is unless the fund asked for it." },
      "tick_any" => { "text" => "Tick any that apply", "help" => "" },
      "benefit_plan" => { "text" => "This is retirement-plan money (an IRA, 401(k) or other benefit plan)", "help" => "" },
      "borrowed_to_invest" => { "text" => "The money was borrowed to make this investment", "help" => "" },
      "disqualifying_event" => { "text" => "The investor has a securities conviction, court order or regulatory bar",
                                 "help" => "A “bad actor” event under Rule 506(d). It stops documents being sent until the fund has reviewed it." },
      "look_through_count" => { "text" => "Owners to count",
                                "help" => "Usually 1. If the company was formed to make this investment, the number of its owners." }
    },
    "choices" => {
      "individual" => {
        "income" => "Income over $200,000 in each of the last two years, and expected this year",
        "joint_income" => "Income with a spouse or partner over $300,000 in each of the last two years, and expected this year",
        "net_worth" => "Net worth over $1,000,000, alone or with a spouse or partner, not counting the main home",
        "professional_licence" => "Holds a Series 7, 65 or 82 license in good standing",
        "none" => "None of these"
      },
      "non_individual" => {
        "entity_assets" => "Total assets over $5,000,000, and not formed to make this investment",
        "all_owners_accredited" => "Every equity owner is an accredited investor",
        "regulated_institution" => "A bank, insurance company, registered adviser or other regulated institution",
        "none" => "None of these"
      },
      "qp" => {
        "individual_investments" => "A person owning at least $5,000,000 in investments",
        "family_company" => "A family-owned company with at least $5,000,000 in investments",
        "entity_investments" => "A company investing at least $25,000,000 on a discretionary basis",
        "none" => "None of these"
      }
    }.transform_values { |texts| texts.map { |meaning, text| { "meaning" => meaning, "text" => text, "hidden" => false } } },
    "checkboxes" => []
  }.freeze
  QUESTIONS = DEFAULT["questions"].keys.freeze

  class << self
    # The posted editor form as the hash that is stored. Nothing is dropped quietly: what is wrong is kept, for #errors to name
    def from_form(form)
      form = form.to_h.deep_stringify_keys
      { "intro" => clean(form["intro"]),
        "questions" => QUESTIONS.index_with { |key| %w[text help].index_with { |part| clean(form.dig("questions", key, part)) } },
        "choices" => LISTS.keys.index_with { |list| choices_from(form.dig("choices", list)) },
        "checkboxes" => rows(form["checkboxes"]).map { |row| { "text" => clean(row["text"]), "required" => row["required"] == "1" } } }
    end

    def default
      new(nil)
    end

    # Computed from the parts in a fixed order: MySQL does not keep the key order of a JSON column
    def digest(shown)
      parts = [shown["audience"], shown["intro"], QUESTIONS.map { |key| shown["questions"][key]&.values_at("text", "help") }] +
              %w[accredited qp].map { |list| shown[list].map { |choice| choice.values_at("id", "text") } }
      Digest::SHA256.hexdigest(JSON.generate(parts))
    end

    def text_digest(text)
      Digest::SHA256.hexdigest(text)
    end

    private

    # Line ends as typed in a browser, and nothing else, are evened out: the words are the lawyer's
    def clean(text)
      text.to_s.scrub.gsub(/\r\n?/, "\n").strip
    end

    # Rails posts a list as { "0" => row, "1" => row }
    def rows(posted)
      posted.respond_to?(:values) ? posted.values.grep(Hash) : []
    end

    # "None of these" last, as in CapHive's own lists; the others in the order they were posted
    def choices_from(posted)
      choices = rows(posted).map { |row| { "meaning" => row["meaning"].to_s, "text" => clean(row["text"]), "hidden" => row["offered"] != "1" } }
      choices.partition { |choice| choice["meaning"] != NONE }.flatten
    end
  end

  def initialize(stored)
    @data = stored.presence || DEFAULT
  end

  def intro = @data["intro"].to_s
  def question(key) = @data["questions"][key]
  def choices(list) = @data["choices"][list]
  def checkboxes = @data["checkboxes"]

  # What one investor reads: hidden choices are left out, and only a company is asked about its owners.
  # A choice's id says its meaning ("income", then "income_2" for a second one with that meaning)
  def shown_to(audience)
    asked = audience == "individual" ? QUESTIONS - ["look_through_count"] : QUESTIONS
    { "audience" => audience, "intro" => intro, "questions" => asked.index_with { |key| question(key).slice("text", "help") },
      "accredited" => offered(audience), "qp" => offered("qp") }
  end

  def digest_for(audience)
    (@digests ||= {})[audience] ||= self.class.digest(shown_to(audience))
  end

  # Whether every investor reads CapHive's own words: the editor then asks for a lawyer's review
  def standard?
    AUDIENCES.all? { |audience| digest_for(audience) == self.class.default.digest_for(audience) }
  end

  # Why these words cannot be saved
  def errors
    [*text_errors, *LISTS.keys.flat_map { |list| choice_errors(list) }, *checkbox_errors]
  end

  private

  def offered(list)
    seen = Hash.new(0)
    choices(list).reject { |choice| choice["hidden"] }.map do |choice|
      count = seen[choice["meaning"]] += 1
      { "id" => count == 1 ? choice["meaning"] : "#{choice['meaning']}_#{count}", "meaning" => choice["meaning"], "text" => choice["text"] }
    end
  end

  def text_errors
    found = []
    found << "The statement is too long (at most #{STATEMENT_LIMIT} characters)" if intro.length > STATEMENT_LIMIT
    found << "Every question needs its wording" if QUESTIONS.any? { |key| question(key)["text"].blank? }
    found << "A question or its help is too long (at most #{TEXT_LIMIT} characters)" if QUESTIONS.any? { |key| too_long?(*question(key).values) }
    found
  end

  # X11 — the meaning is one of CapHive's, "None of these" stays, and somebody can still qualify
  def choice_errors(list)
    name = { "individual" => "People", "non_individual" => "Companies", "qp" => "Qualified purchaser" }[list]
    all = choices(list)
    shown = all.reject { |choice| choice["hidden"] }
    found = []
    found << "#{name}: choose a meaning for every choice" if all.any? { |choice| LISTS[list].exclude?(choice["meaning"]) }
    found << "#{name}: write the words of every choice" if all.any? { |choice| choice["text"].blank? }
    found << "#{name}: a choice is too long (at most #{TEXT_LIMIT} characters)" if all.any? { |choice| too_long?(choice["text"]) }
    found << "#{name}: at most #{MAX_CHOICES} choices" if all.size > MAX_CHOICES
    found << "#{name}: two choices have the same words" if shown.uniq { |choice| choice["text"] }.size < shown.size
    found << "#{name}: \"None of these\" must always be offered" if shown.none? { |choice| choice["meaning"] == NONE }
    found << "#{name}: offer at least one choice that qualifies" if shown.none? { |choice| choice["meaning"] != NONE }
    found
  end

  def checkbox_errors
    texts = checkboxes.pluck("text")
    found = []
    found << "Write the words of every checkbox" if texts.any?(&:blank?)
    found << "A checkbox is too long (at most #{TEXT_LIMIT} characters)" if texts.any? { |text| too_long?(text) }
    found << "At most #{MAX_CHECKBOXES} checkboxes" if texts.size > MAX_CHECKBOXES
    found << "Two checkboxes have the same words" if texts.uniq.size < texts.size
    found
  end

  def too_long?(*texts)
    texts.any? { |text| text.to_s.length > TEXT_LIMIT }
  end
end
