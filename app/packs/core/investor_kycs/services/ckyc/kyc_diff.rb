# Compares the verified KYCs that share a CKYC identity before an update (design ⑧, E44). An update
# sends one KYC's details: the most recently verified one (assumption A45). When the KYCs disagree,
# the user sees which parts differ and which KYC will be sent before confirming.
module Ckyc
  class KycDiff
    SECTIONS = {
      "Name" => %w[prefix first_name middle_name last_name],
      "Gender" => %w[gender],
      "Father's or spouse's name" => %w[relation_flag relation_first_name relation_last_name],
      "Mother's name" => %w[mother_first_name mother_last_name],
      "Permanent address" => Ckyc::RegistrationDetails::ADDRESS_PARTS.map { |part| "perm_#{part}" },
      "Current address" => Ckyc::RegistrationDetails::ADDRESS_PARTS.map { |part| "curr_#{part}" },
      "Mobile" => %w[mobile],
      "Email" => %w[email]
    }.freeze

    ADDRESS_KINDS = %w[perm curr].freeze

    attr_reader :identity

    def initialize(identity)
      @identity = identity
    end

    # Verified KYCs of the person, most recently verified (changed) first
    def kycs
      @kycs ||= identity.investor_kycs.where(verified: true).order(updated_at: :desc, id: :desc).to_a
    end

    def source = kycs.first

    # Labels of the sections that differ between the KYCs, e.g. ["Permanent address"]
    def differences
      return [] if kycs.size < 2

      @differences ||= begin
        values = kycs.map { |kyc| section_values(kyc) }
        labels = SECTIONS.keys.select { |label| values.map { |v| v[label] }.uniq.size > 1 }
        labels.unshift("Date of birth") if kycs.map(&:birth_date).uniq.size > 1
        labels
      end
    end

    # What each KYC holds for each differing section, as shown to the user:
    # [["Permanent address", ["12 Marine Drive, Mumbai, Mumbai, Maharashtra, 400001", "5 Civil Lines, ..."]], ...]
    def table
      differences.map { |label| [label, kycs.map { |kyc| display(kyc, label) }] }
    end

    private

    # State and district names for every address shown, in one query
    def place_names
      @place_names ||= begin
        states = kycs.flat_map { |kyc| ADDRESS_KINDS.map { |kind| details_for(kyc)["#{kind}_state"].to_s.upcase } }.compact_blank.uniq
        rows = CkycDistrict.where(state_code: states).distinct.pluck(:state_code, :state_name, :district_code, :district_name)
        { states: rows.to_h { |state, name, _, _| [state, name] },
          districts: rows.to_h { |state, _, district, name| [[state, district.to_i], name] } }
      end
    end

    def details_for(kyc)
      (@details ||= {})[kyc.id] ||= Ckyc::RegistrationDetails.for(kyc, **registry_answers, pincode_cache:).tap do |details|
        details.copy_permanent_to_current if details.perm_current_same
      end
    end

    def display(kyc, label)
      return kyc.birth_date ? I18n.l(kyc.birth_date) : "" if label == "Date of birth"

      details = details_for(kyc)
      case label
      when "Permanent address", "Current address"
        kind = label.start_with?("Permanent") ? "perm" : "curr"
        [details["#{kind}_line1"], details["#{kind}_line2"], details["#{kind}_line3"], details["#{kind}_city"],
         place_names[:districts][[details["#{kind}_state"].to_s.upcase, details["#{kind}_district"].to_i]],
         place_names[:states][details["#{kind}_state"].to_s.upcase] || details["#{kind}_state"], details["#{kind}_pincode"]].compact_blank.join(", ")
      when "Father's or spouse's name"
        name = [details.relation_first_name, details.relation_last_name].compact_blank.join(" ")
        name.present? ? "#{details.relation_label}: #{name}" : ""
      when "Gender" then Ckyc::RegistrationDetails::GENDERS.fetch(details.gender.to_s, details.gender.to_s)
      else SECTIONS.fetch(label).map { |name| details[name] }.compact_blank.join(" ")
      end
    end

    # The person's latest KRA and CKYC answers, read once for all their KYCs (same PAN, same person)
    def registry_answers
      @registry_answers ||= begin
        rows = KycData.where(investor_kyc_id: kycs.map(&:id), PAN: identity.pan).order(:id).to_a
        { kra_data: rows.rfind { |row| row.source == "kra" }, ckyc_data: rows.rfind { |row| row.source == "ckyc" } }
      end
    end

    # Every saved pincode of the person's KYCs, looked up in one query
    def pincode_cache
      @pincode_cache ||= CkycDistrict.pairs_by_pincode(kycs.flat_map { |kyc| kyc.ckyc_details.to_h.values_at("perm_pincode", "curr_pincode") })
    end

    def section_values(kyc)
      details = details_for(kyc)
      SECTIONS.transform_values { |names| names.map { |name| details[name].to_s.squish.downcase } }
    end
  end
end
