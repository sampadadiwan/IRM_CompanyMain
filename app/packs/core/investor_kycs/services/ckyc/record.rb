# Reads a stored CKYC download (design ⑤, D13). CKYC 1.0 under Digio's v1.3 document and CKYC 2.0 download the
# same shape: { "ckyc_no", "personal_details", "id_details", "image_details" }. KycData's readers go through here.
module Ckyc
  class Record
    # The download calls the correspondence address "curr_"; KycData asks for it by its older name, "corr_"
    V2_KEY = ->(key) { key.to_s.sub(/\Acorr_address_/, "curr_address_") }

    attr_reader :response, :version

    def initialize(response, version = 2)
      @response = response.is_a?(Hash) ? response : {}
      @version = version
    end

    # Every stored download reads the same shape, but callers still need the source API version.
    def v2? = version.to_i == 2

    def usable?
      personal_details.present?
    end

    def personal_details
      details = response["personal_details"]
      details.is_a?(Hash) ? details : {}
    end

    # A personal_details value by its older name. District codes that are numbers (CERSAI's list), not names,
    # are left out of addresses until they are mapped. The document's download gives first, middle and last
    # names without a full name, so the full name is built from them when it is missing.
    def [](key)
      key = key.to_s
      value = personal_details[V2_KEY.call(key)]
      return nil if key.end_with?("_address_dist") && value.to_s.match?(/\A\d+\z/)
      return personal_details.values_at("first_name", "middle_name", "last_name").compact_blank.join(" ").presence if key == "full_name" && value.blank?

      value
    end

    def ckyc_number
      response["ckyc_no"].presence || personal_details["ckyc_number"]
    end

    def phone
      number = personal_details["mobile_no"].to_s.strip
      number.presence && "#{personal_details['mobile_isd_code'].to_s.strip}#{number}"
    end

    # [{ "image_type", "data" (plain base64), "type" (jpg/pdf) }]
    def images
      Array(response["image_details"]).filter_map do |image|
        next unless image.is_a?(Hash) && image["data"].present?

        { "image_type" => image["type"].to_s, "data" => image["data"].to_s.sub(/\Adata:[^,]*,/, ""), "type" => image["extension"].to_s }
      end
    end

    # The record without its images (and its related persons' images), for the JSON table on the KYC data page
    def without_images
      kept = response.except("image_details")
      persons = kept["related_person_details"]
      return kept unless persons.is_a?(Array)

      kept.merge("related_person_details" => persons.map { |person| person.is_a?(Hash) ? Cersai::Translator.without_person_files(person) : person })
    end
  end
end
