require "administrate/field/number"

# One of a firm's Jarvis allowances in Admin › Entity settings (design D9). A number, or blank for "use the default":
# the form shows the default and the ceiling as a hint so a super admin sees what blank means without opening code.
class JarvisAllowanceField < Administrate::Field::Number
  # @return [Symbol] the JarvisLimits key, e.g. :lookups_per_minute for jarvis_lookups_per_minute
  def limit_key
    attribute.to_s.delete_prefix("jarvis_").to_sym
  end

  def default_value = JarvisLimits::DEFAULTS.fetch(limit_key)

  def ceiling = JarvisLimits::CEILINGS.fetch(limit_key)

  # "Blank = default 30 (1 to 120)"
  def hint
    range = ceiling.end ? "#{ceiling.begin} to #{ceiling.end}" : "at least #{ceiling.begin}"
    "Blank = default #{default_value} (#{range})"
  end
end
