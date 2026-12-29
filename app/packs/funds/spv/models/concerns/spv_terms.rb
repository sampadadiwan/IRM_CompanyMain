# The SPV facts a template holds as defaults and an SPV keeps as its own (design ①, D1). Shared so the two
# validate alike; limits match the column limits.
module SpvTerms
  extend ActiveSupport::Concern

  STRUCTURES = { "llc" => "LLC", "series_llc" => "Series LLC" }.freeze
  EXEMPTIONS = { "506b" => "506(b)", "506c" => "506(c)" }.freeze
  IC_EXEMPTIONS = { "3c1" => "3(c)(1)", "3c7" => "3(c)(7)" }.freeze

  included do
    validates :structure, inclusion: { in: STRUCTURES.keys }
    validates :exemption, inclusion: { in: EXEMPTIONS.keys }
    validates :ic_exemption, inclusion: { in: IC_EXEMPTIONS.keys }
    validates :formation_state, length: { maximum: 2 }
    validates :default_unit_type, presence: true, length: { maximum: 40 }
    # fund_close is required on every commitment, so an SPV always needs a name for it
    validates :fund_close_name, presence: true, length: { maximum: 40 }
    # Blank means no cap (E4)
    validates :max_investors, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  end

  def structure_label
    STRUCTURES[structure]
  end

  def exemption_label
    EXEMPTIONS[exemption]
  end

  def ic_exemption_label
    IC_EXEMPTIONS[ic_exemption]
  end

  def cap_label
    max_investors ? max_investors.to_s : "No cap"
  end
end
