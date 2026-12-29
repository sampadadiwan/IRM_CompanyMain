require "administrate/field/base"

# A secret that is never shown back once saved (CKYC connection API secret, openspec/changes/archive/2026-12-24-ckyc-2-0-digio):
# show/index print only whether one is set; the form is an empty password field and a blank submit keeps
# the saved value (the model's writer ignores blank).
class WriteOnlySecretField < Administrate::Field::Base
  MASK = "••••••••".freeze

  def to_s
    data.present? ? MASK : ""
  end

  def hint
    options[:hint]
  end
end
