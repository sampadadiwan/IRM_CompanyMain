require "administrate/field/select"

# A select whose collection is [label, value] pairs, shown by its label on the show and index pages
# (Administrate's Select prints the stored value: "not_tested" instead of "Not tested").
class LabelledSelectField < Administrate::Field::Select
  def label
    pair = Array(selectable_options).find { |option| option.is_a?(Array) && option[1].to_s == data.to_s }
    pair ? pair[0] : data.to_s.humanize
  end
end
