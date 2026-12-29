# frozen_string_literal: true

# Reads the values of one step, from the model or from the card's form, against the action's own FIELDS. Nothing sent is trusted: an unknown
# value is refused (never ignored), a colleague's name must match exactly one person, and an empty value never clears a field (X2).
class JarvisActionInputs
  MAX_TEXT = 2_000
  MAX_NAMES = 5
  MAX_LINE = 255
  # Digits and a point only: "1,00,000" or "12abc" would be read as another number
  NUMBER = /\A\d{1,15}(\.\d{1,8})?\z/

  def initialize(action_class, user, raw)
    @action_class = action_class
    @user = user
    @raw = raw.respond_to?(:to_h) ? raw.to_h.stringify_keys : {}
  end

  # Every problem at once, not the first: the person is then asked for all that is missing in one question
  # @return [Array(Hash, nil), Array(nil, String)]
  def read
    names = @action_class.fields.map(&:name)
    unknown = @raw.keys - names
    return [nil, "#{@action_class.key} does not take #{unknown.join(', ')}. It takes: #{names.join(', ')}."] if unknown.any?

    values = {}
    problems = []
    @action_class.fields.each do |field|
      given = @raw[field.name]
      if given.nil? || given.to_s.strip.empty?
        problems << blank_words(field) if field.required || @raw.key?(field.name)
        next
      end
      value, problem = public_send(:"read_#{field.type}", field, given)
      problem ? problems << problem : values[field.name] = value
    end
    problems.any? ? [nil, problems.join(" ")] : [values, nil]
  end

  def read_text(field, given)
    text = given.to_s.strip
    text.length > MAX_TEXT ? [nil, "#{field.label} is too long (#{MAX_TEXT} letters at most)."] : [text, nil]
  end

  def read_line(field, given)
    text = given.to_s.squish
    text.length > MAX_LINE ? [nil, "#{field.label} is too long (#{MAX_LINE} letters at most)."] : [text, nil]
  end

  # Kept as text, so 10 and 10.0 are one value and nothing is rounded
  def read_number(field, given)
    text = given.to_s.strip
    return [nil, "#{field.label} must be a plain number, such as 10 or 2500000.50."] unless text.match?(NUMBER)

    number = text.to_d
    [number.frac.zero? ? number.to_i.to_s : number.to_s("F"), nil]
  end

  def read_date(field, given)
    [Date.iso8601(given.to_s).iso8601, nil]
  rescue Date::Error
    [nil, "#{field.label} must be a date as YYYY-MM-DD."]
  end

  def read_list(field, given)
    found = field.in.find { |word| word.casecmp?(given.to_s.strip) }
    found ? [found, nil] : [nil, "#{field.label} must be one of: #{field.in.join(', ')}."]
  end

  # "step 1" is what that step of the same plan makes; its action checks that there is such a step
  def read_id(field, given)
    number = JarvisAction.step_number(given)
    return ["step:#{number}", nil] if number

    given.to_s.match?(/\A[1-9]\d{0,17}\z/) ? [given.to_s, nil] : [nil, "#{field.label} must be a number from a lookup."]
  end

  # The form sends an id, the model a name
  def read_person(field, given)
    # An id gets the same question as a name: someone the card could not name is never given anything
    if given.to_s.match?(/\A\d+\z/)
      colleague = EntityStaff.for(@user.entity).users.find_by(id: given.to_s)
      return colleague ? [colleague.id.to_s, nil] : [nil, "#{field.label}: that person is not at your firm. Ask who they mean."]
    end

    staff = EntityStaff.for(@user.entity).users.where(active: true).order(:first_name, :last_name).to_a
    return [@user.id.to_s, nil] if %w[me myself].include?(given.to_s.strip.downcase)

    found = matching(staff, given)
    return [found.first.id.to_s, nil] if found.one?
    return [nil, "Nobody at your firm is called #{given.to_s.truncate(60)}. Ask who they mean."] if found.empty?

    [nil, "Which #{given.to_s.truncate(60)}: #{found.first(MAX_NAMES).map(&:full_name).to_sentence(two_words_connector: ' or ', last_word_connector: ', or ')}?"]
  end

  private

  # The whole name first; otherwise every word said must be in the name ("Arjun" for "Arjun Rao")
  def matching(staff, given)
    wanted = JarvisNameFold.tokens(given)
    return [] if wanted.empty?

    folded = staff.index_with { |person| JarvisNameFold.tokens(person.full_name) }
    exact = staff.select { |person| folded[person] == wanted }
    exact.any? ? exact : staff.select { |person| (wanted - folded[person]).empty? }
  end

  def blank_words(field)
    return "#{field.label} is needed." if field.required

    "#{field.label} can't be cleared. Jarvis changes values, it never removes them."
  end
end
