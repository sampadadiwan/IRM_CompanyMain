# What a US SPV asks its investors to declare, held as defaults on the template and as its own on each SPV
# (us-spv-investor-onboarding, design card ⑧). Nothing stored means CapHive's words, 12 months, earlier declarations
# taken and no checkboxes: what every SPV did before.
module SpvDeclarationRules
  extend ActiveSupport::Concern

  COLUMNS = %w[declaration_terms declaration_valid_months declaration_reuse].freeze

  included do
    # The columns are asked for first: the code can be live before the migration is, on every site
    validates :declaration_valid_months, if: -> { has_attribute?("declaration_valid_months") },
                                         numericality: { only_integer: true, in: DeclarationWording::MONTHS, message: "must be from 1 to 60" }
    validate :declaration_wording_fits, if: -> { has_attribute?("declaration_terms") && will_save_change_to_declaration_terms? }
  end

  def declaration_wording
    DeclarationWording.new(self["declaration_terms"]) if has_attribute?("declaration_terms")
  end

  private

  # X11, X12
  def declaration_wording_fits
    declaration_wording.errors.each { |message| errors.add(:base, message) }
  end
end
