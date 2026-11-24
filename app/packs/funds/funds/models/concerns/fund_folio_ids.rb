# Auto-assigned folio IDs, switched on per fund with the auto_folio_id feature (FundEnabled).
#
# The next folio ID is the fund's prefix (folio_id_prefix, default "F-") followed by one past the
# highest number already used after that prefix in the fund, zero-padded to FOLIO_ID_DIGITS:
# F-0001, F-0002… Folio IDs that don't follow the pattern (hand-typed "ABC-7", or a different
# prefix) are ignored, so a fund that switches the feature on part-way keeps its existing folios
# and simply continues numbering after the highest matching one.
#
# CapitalCommitment#assign_folio_id calls this; evergreen funds keep their own scheme
# (FolioOpener.next_folio_id).
module FundFolioIds
  extend ActiveSupport::Concern

  DEFAULT_FOLIO_ID_PREFIX = "F-".freeze
  FOLIO_ID_DIGITS = 4

  included do
    normalizes :folio_id_prefix, with: ->(v) { v.strip.presence }
    validates :folio_id_prefix, length: { maximum: 10 }, allow_blank: true
  end

  def auto_folio_id?
    features.set?(:auto_folio_id)
  end

  def effective_folio_id_prefix
    folio_id_prefix.presence || DEFAULT_FOLIO_ID_PREFIX
  end

  # skip: how many numbers past the next free one to jump — used when a concurrent save took it
  def next_folio_id(skip: 0)
    prefix = effective_folio_id_prefix
    pattern = /\A#{Regexp.escape(prefix)}(\d+)\z/
    # Only this fund's folios that start with the prefix, and only the folio_id column
    used = capital_commitments.where("folio_id LIKE ?", "#{Fund.sanitize_sql_like(prefix)}%")
                              .pluck(:folio_id).filter_map { |f| f[pattern, 1]&.to_i }
    "#{prefix}#{(used.max.to_i + 1 + skip).to_s.rjust(FOLIO_ID_DIGITS, '0')}"
  end
end
