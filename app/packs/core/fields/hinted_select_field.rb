require "administrate/field/select"

# A select with a line of help under it (and the same text as a tooltip on the label), for settings where the
# allowed values need explaining. Options: hint:, label: (defaults to the humanized attribute) and placeholder:
# (shown while nothing is picked; defaults to "Select...").
class HintedSelectField < Administrate::Field::Select
  def hint
    options[:hint]
  end

  def label
    options[:label]
  end

  def placeholder
    options.fetch(:placeholder, "Select...")
  end
end
