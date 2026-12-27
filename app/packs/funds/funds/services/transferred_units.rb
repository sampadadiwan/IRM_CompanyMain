# frozen_string_literal: true

# Which remittances or distribution payments are a buyer's copies made by a transfer of units, and which of those had their units
# moved (or redeemed) with it, so that nothing is left to issue or redeem.
#
# FundUnitTransferService copies the seller's past remittances and payments to the buyer, but moves the units as ONE block with no
# owner. The copy therefore never owns units, and looked as if they had still to be issued: Allocate Units issued them a second time,
# and Redeem Units redeemed them a second time (the block that moved was already net of what the seller had redeemed).
#
#   moved = TransferredUnits.for_remittances([33628])
#   moved.with_units            # => { 33628 => "Transfer from BR1-009 to BR1-011" }  the seller had units for it before the transfer
#   moved.paid_since(33628)     # => cents the buyer has paid since: units are still due on these
#   moved.settled               # => [33628]  with units, and nothing paid since: nothing left to do
class TransferredUnits
  # A holding sold on more often than this is not followed further back
  MAX_HOPS = 5
  # The transfer's id on both records. The second name is the one used until September 2025
  TOKENS = ["transfer_id", "Transfer ID"].freeze
  # How the notes named the seller's record before "orig_id" was kept
  ORIGINAL = /original (?:remittance|payment) ID: (\d+)/i

  Copy = Struct.new(:origin_id, :notes, :created_at)

  # @param ids [Array<Integer>, ActiveRecord::Relation]
  def self.for_remittances(ids) = new(CapitalRemittance, :capital_call_id, ids)
  def self.for_distribution_payments(ids) = new(CapitalDistributionPayment, :capital_distribution_id, ids)

  def initialize(model, parent, ids)
    @model = model
    @parent = parent
    @ids = ids.is_a?(ActiveRecord::Relation) ? ids.select(:id) : ids
  end

  # @return [Hash{Integer=>String}] every copy among them, with the transfer's own words
  def copies = @copies ||= found.transform_values(&:notes)

  # @return [Hash{Integer=>String}] the copies whose units came with the transfer
  def with_units
    @with_units ||= begin
      moved = []
      # Each copy, and the seller's record it is followed back to
      open = found
      MAX_HOPS.times do
        break if open.empty?

        owned = units_of(open.values.map(&:origin_id))
        # The seller's own units were there when the copy was made: they were in the block that moved
        done, rest = open.partition { |_, copy| there_at?(owned[copy.origin_id], copy.created_at) }.map(&:to_h)
        moved.concat(done.keys)
        # The seller had bought it too: look at the one they were given
        before = rest.empty? ? {} : read(rest.values.map(&:origin_id))
        open = rest.filter_map { |id, copy| [id, before[copy.origin_id]] if before[copy.origin_id] }.to_h
      end
      copies.slice(*moved)
    end
  end

  # @return [Numeric] cents paid on a copied remittance after the transfer. Payments the transfer handled carry its id
  def paid_since(id) = payments_since.fetch(id, 0)

  # @return [Array<Integer>] the copies with nothing left to issue or redeem
  def settled = with_units.keys.reject { |id| paid_since(id).positive? }

  private

  def found = @found ||= read(@ids)

  # Only a buyer can have a copy, and a buyer has units that no call or distribution issued. Asked first, so that a call with no transfer
  # behind it reads no rows. json_fields is read in Ruby: the test database spells JSON paths differently
  def read(ids)
    buyers = FundUnit.unscope(:order).where(owner_id: nil).where("fund_units.quantity > 0").select(:capital_commitment_id)
    columns = [:id, @parent, :json_fields, :created_at, (:notes if noted?)].compact
    rows = @model.unscope(:order).where(id: ids, capital_commitment_id: buyers).pluck(*columns)
    twins = twins_of(rows)
    rows.filter_map do |id, parent_id, fields, created_at, notes|
      fields = {} unless fields.is_a?(Hash)
      words = fields["transfer_notes"].presence || notes.to_s[/Transfer from .*/m].presence
      origin = fields["orig_id"].presence&.to_i || words.to_s[ORIGINAL, 1]&.to_i || twins[[parent_id, token(fields)]]
      # The seller's own record can name itself
      [id, Copy.new(origin, words.to_s.split(", ").first.presence || "Transfer", created_at)] if origin && origin != id && origin.positive?
    end.to_h
  end

  # Payments copied before September 2025 name no original. It is the older record of the same call or distribution with the same transfer id
  # @return [Hash{Array=>Integer}] [parent id, transfer id] => the oldest record's id
  def twins_of(rows)
    unnamed = rows.select { |row| row[2].is_a?(Hash) && token(row[2]) && row[2]["orig_id"].blank? }
    return {} if unnamed.empty?

    @model.unscope(:order).where(@parent => unnamed.pluck(1).uniq).pluck(:id, @parent, :json_fields)
          .select { |_, _, fields| fields.is_a?(Hash) && token(fields) }
          .group_by { |_, parent_id, fields| [parent_id, token(fields)] }.transform_values { |list| list.map(&:first).min }
  end

  def token(fields) = fields.values_at(*TOKENS).compact.first
  def noted? = @model.column_names.include?("notes")

  # Deleted ones too: a seller's unit deleted after the transfer had still moved
  # @return [Hash{Integer=>Array}] owner id => [[owner id, made at, deleted at], ...]
  def units_of(ids)
    FundUnit.with_deleted.unscope(:order).where(owner_type: @model.name, owner_id: ids.uniq).pluck(:owner_id, :created_at, :deleted_at).group_by(&:first)
  end

  def there_at?(units, time) = units.to_a.any? { |_, made_at, deleted_at| made_at <= time && (deleted_at.nil? || deleted_at > time) }

  def payments_since
    return {} unless @model == CapitalRemittance

    @payments_since ||= CapitalRemittancePayment.unscope(:order).where(capital_remittance_id: with_units.keys).pluck(:capital_remittance_id, :amount_cents, :json_fields)
                                                .reject { |_, _, fields| fields.is_a?(Hash) && token(fields) }
                                                .group_by(&:first).transform_values { |list| list.sum { |row| row[1] } }
  end
end
