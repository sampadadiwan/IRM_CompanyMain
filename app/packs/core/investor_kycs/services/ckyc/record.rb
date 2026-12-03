# Reads a stored CKYC download, whichever API fetched it (design ⑤, D4):
# - version 1 (CKYC 1.0, before this change): { "success", "download_response" => { "personal_details", "images" } }
# - version 2 (CKYC 2.0 via the hosted Digio service): { "ckyc_no", "personal_details", "id_details", "image_details" }
# KycData's readers go through here, so old 1.0 results keep showing after the switch (E19).
module Ckyc
  class Record
    # 2.0 calls the correspondence address "curr_", 1.0 called it "corr_"
    V2_KEY = ->(key) { key.to_s.sub(/\Acorr_address_/, "curr_address_") }

    attr_reader :response, :version

    def initialize(response, version)
      @response = response.is_a?(Hash) ? response : {}
      # A 1.0 download kept on a row that has moved to 2.0 (A51) is read the 1.0 way until 2.0 replaces it
      @version = version.to_i == 2 && !@response.key?("download_response") ? 2 : 1
    end

    def v2? = version == 2

    def usable?
      return false if response.blank?

      v2? ? personal_details.present? : response["success"] != false
    end

    def personal_details
      (v2? ? response["personal_details"] : response.dig("download_response", "personal_details")) || {}
    end

    # A personal_details value by its 1.0 name. 2.0 district codes are numbers (CERSAI's list), not
    # names, so they are left out of addresses until phase 5 maps them.
    def [](key)
      key = key.to_s
      value = personal_details[v2? ? V2_KEY.call(key) : key]
      return nil if v2? && key.end_with?("_address_dist") && value.to_s.match?(/\A\d+\z/)

      value
    end

    def ckyc_number
      v2? ? (response["ckyc_no"].presence || personal_details["ckyc_number"]) : personal_details["ckyc_reference_id"]
    end

    def phone
      if v2?
        number = personal_details["mobile_no"].to_s.strip
        number.presence && "#{personal_details['mobile_isd_code'].to_s.strip}#{number}"
      else
        "#{personal_details['mob_code']&.strip}#{personal_details['mobile_no']&.strip}"
      end
    end

    # [{ "image_type", "data" (plain base64), "type" (jpg/pdf) }] for both versions
    def images
      return Array(response.dig("download_response", "images")) unless v2?

      Array(response["image_details"]).filter_map do |image|
        next unless image.is_a?(Hash) && image["data"].present?

        { "image_type" => image["type"].to_s, "data" => image["data"].to_s.sub(/\Adata:[^,]*,/, ""), "type" => image["extension"].to_s }
      end
    end

    # The record without its images, for the JSON table on the KYC data page
    def without_images
      v2? ? response.except("image_details") : response["download_response"]&.except("images")
    end
  end
end
