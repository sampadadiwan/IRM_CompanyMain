# The investment opportunity side of "IO to SPV" (design ③): its conversions, and whether it is frozen.
module SpvSource
  extend ActiveSupport::Concern

  included do
    has_many :spv_conversions, dependent: :destroy
  end

  # Frozen while an SPV exists (or is being made) from this opportunity. Memoised: list rows and menus ask often.
  # A data rule, not a feature switch: it holds even if the firm's SPV feature is later switched off.
  def spv_converted?
    return @spv_converted if defined?(@spv_converted)

    @spv_converted = spv_conversions.live.exists?
  end

  # The live conversion, for "View SPV" and the "already has an SPV" blocker
  def spv_conversion
    spv_conversions.live.order(:id).last
  end

  def reload(*)
    remove_instance_variable(:@spv_converted) if defined?(@spv_converted)
    super
  end
end
