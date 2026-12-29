# frozen_string_literal: true

# The colleague a question names: "what have I asked Kabir to do". Looked for among the people already on the rows the user may see and the
# staff of the user's firm. "me" is the user. Only names are ever returned: no email address, phone or sign-in.
module PersonNamed
  ME = %w[me myself i mine].freeze

  module_function

  # @param rows [ActiveRecord::Relation] the rows the user may see
  # @param column [Symbol] the person column on them, e.g. :assigned_to_id
  # @return [Array(Array<Integer>, String)] [ids, nil], or [nil, why it is not clear who is meant]
  def find(user, name, rows, column)
    wanted = name.to_s.squish.downcase
    return [[user.id], nil] if ME.include?(wanted)

    on_rows = rows.unscope(:order, :select, :includes).where.not(column => nil).distinct.pluck(column)
    people = User.where(id: on_rows).or(User.where(entity_id: user.entity_id)).pluck(:id, :first_name, :last_name).map { |id, *names| [id, names.join(" ").squish] }
    found = people.select { |_id, full| full.downcase.include?(wanted) }
    # "Kabir Shah" is that person even when there is a "Kabir Shahani"
    exact = found.select { |_id, full| full.casecmp?(wanted) }
    found = exact if exact.any?

    return [nil, "Nobody called #{name.to_json} is on these records or works at the firm. Ask the user for the name."] if found.empty?
    return [nil, "#{name.to_json} could be #{found.map(&:last).uniq.sort.first(10).to_sentence(two_words_connector: ' or ', last_word_connector: ' or ')}. Ask the user which one."] if found.map(&:last).uniq.many?

    [found.map(&:first), nil]
  end
end
