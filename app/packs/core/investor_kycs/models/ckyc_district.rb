# CERSAI's CKYC 2.0 district master (design ⑦): state code, district code and name, and the pincodes
# of each district. A registration sends district codes, and CERSAI rejects a pincode that is not in
# the district and state given, so the details form checks it first (E24) and narrows the district
# list by pincode (E28). One row per (district, pincode); a district with no pincode has one row
# with pincode nil.
#
# Loaded by `rake ckyc:import_districts` from db/data/ckyc (districts.csv from Digio's "CKYC Upload
# Request Payload" workbook, pincodes.csv from its pincode_master_2_0 script) - assumption A11.
class CkycDistrict < ApplicationRecord
  DATA_DIR = Rails.root.join("db/data/ckyc")

  scope :in_state, ->(state_code) { where(state_code: state_code.to_s.upcase) }

  # [[district_name, district_code]] for a state, or for a pincode when one is given (E28)
  def self.options_for(state_code: nil, pincode: nil)
    rows = pincode.present? ? where(pincode: pincode.to_s.strip) : in_state(state_code)
    rows = rows.in_state(state_code) if pincode.present? && state_code.present?
    rows.distinct.order(:district_name).pluck(:district_name, :district_code)
  end

  # [{ name:, code:, state: }] of the districts a pincode belongs to, whatever state is selected (E28)
  def self.choices_for_pincode(pincode)
    where(pincode: pincode.to_s.strip).distinct.order(:district_name).pluck(:district_name, :district_code, :state_code)
                                      .map { |name, code, state| { name:, code:, state: } }
  end

  def self.state_name(state_code)
    in_state(state_code).pick(:state_name)
  end

  def self.district_name(state_code, district_code)
    in_state(state_code).where(district_code: district_code.to_i).pick(:district_name)
  end

  # The (state_code, district_code) pairs a pincode belongs to
  def self.for_pincode(pincode)
    where(pincode: pincode.to_s.strip).distinct.pluck(:state_code, :district_code)
  end

  # { pincode => [[state_code, district_code]] } for many pincodes in one query (unknown ones map to [])
  def self.pairs_by_pincode(pincodes)
    pincodes = pincodes.map { |pin| pin.to_s.strip }.compact_blank.uniq
    found = where(pincode: pincodes).distinct.pluck(:pincode, :state_code, :district_code).group_by(&:first)
    pincodes.index_with { |pin| (found[pin] || []).map { |_, state, district| [state, district] } }
  end

  def self.pincode_known?(pincode)
    exists?(pincode: pincode.to_s.strip)
  end

  # Builds every row from the CSVs; only: limits it to some state codes (tests)
  def self.rows_from_files(only: nil)
    districts = CSV.read(DATA_DIR.join("districts.csv"), headers: true).index_by do |row|
      [row["state_code"], row["district_code"].to_i]
    end
    districts = districts.select { |(state, _), _| Array(only).include?(state) } if only
    rows = []
    with_pincode = Set.new
    CSV.foreach(DATA_DIR.join("pincodes.csv"), headers: true) do |pin|
      district = districts[[pin["state_code"], pin["district_code"].to_i]]
      next unless district

      with_pincode << [district["state_code"], district["district_code"].to_i]
      rows << row_for(district, pin["pincode"])
    end
    districts.each { |key, district| rows << row_for(district, nil) unless with_pincode.include?(key) }
    rows
  end

  def self.row_for(district, pincode)
    { state_code: district["state_code"], state_name: district["state_name"], district_code: district["district_code"].to_i,
      district_name: district["district_name"], pincode: }
  end
  private_class_method :row_for

  # Replaces the master in one transaction; returns the number of rows
  def self.import!(only: nil)
    rows = rows_from_files(only:)
    transaction do
      only ? where(state_code: only).delete_all : delete_all
      rows.each_slice(2000) { |slice| insert_all!(slice) }
    end
    rows.size
  end
end
