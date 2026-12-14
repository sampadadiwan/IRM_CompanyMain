# Builds Digio's register_ckyc_request and its files for one individual from the KYC and its saved
# CKYC details (design ⑧). Field names and domains follow Digio's "CKYC Upload Request Payload"
# workbook (client fields, v2 domains).
#
# Files go up as multipart parts named file01.jpg, file02.pdf, ... and image_details names each part
# with its CERSAI image type: 02 photograph, 03 PAN, the proof of address's OVD type, and the client
# declaration when the fund uploaded a signed one. The undertaking is left to the service, which
# attaches CERSAI's template (1-4 by Aadhaar x create/update) when the client sends none
# (assumption A36).
#
# The registry takes at most 500 KB of documents per submission, 60 KB of it kept for the undertaking,
# so our files may total 440 KB (X16, assumption A37).
module Ckyc
  class RegistrationPayload
    class TooLarge < StandardError; end

    MAX_BYTES = 500.kilobytes
    UNDERTAKING_RESERVE = 60.kilobytes
    # The declaration, when uploaded, counts too
    TOO_LARGE_MESSAGE = "Documents are too large for the registry: the photo, PAN card, address proof and any signed declaration " \
                        "must be under #{(MAX_BYTES - UNDERTAKING_RESERVE) / 1.kilobyte} KB together. Replace the largest scans with smaller ones.".freeze
    # A declaration the investor signed, uploaded on the KYC by the fund (optional for the registry)
    DECLARATION_TAG = "CKYC Declaration".freeze

    # Our proof of address -> CERSAI OVD letter and image type
    OVD = {
      "PASSPORT" => %w[A 05], "VOTER_ID" => %w[B 07], "DRIVING_LICENCE" => %w[D 06], "AADHAAR" => %w[E 04],
      "NREGA_JOB_CARD" => %w[F 08], "NPR_LETTER" => %w[G 35]
    }.freeze
    PHOTO_TYPE = "02".freeze
    PAN_TYPE = "03".freeze
    DECLARATION_TYPE = "KYC_DECLARATION".freeze

    attr_reader :investor_kyc, :details, :identity, :kind

    def initialize(investor_kyc, kind: "registration", details: nil)
      @investor_kyc = investor_kyc
      @identity = investor_kyc.ckyc_identity
      @kind = kind
      @details = details || Ckyc::RegistrationDetails.for(investor_kyc)
    end

    def update? = kind == "update"

    # [{ name:, type:, document: }] in upload order
    def file_entries
      @file_entries ||= begin
        picks = [[details.document(details.photo_document_id), PHOTO_TYPE],
                 [details.document(details.pan_document_id), PAN_TYPE],
                 [details.document(details.poa_document_id), OVD.dig(details.poa_type, 1)]]
        declaration = self.class.declaration_for(investor_kyc)
        picks << [declaration, DECLARATION_TYPE] if declaration
        picks.select { |doc, type| doc && type }.each_with_index.map do |(doc, type), i|
          { name: format("file%<n>02d.%<ext>s", n: i + 1, ext: extension(doc)), type:, document: doc }
        end
      end
    end

    def total_bytes
      file_entries.sum { |entry| entry[:document].file&.size.to_i }
    end

    def too_large?
      total_bytes > MAX_BYTES - UNDERTAKING_RESERVE
    end

    def check_size!
      raise TooLarge, TOO_LARGE_MESSAGE if too_large?
    end

    # { "file01.jpg" => io } - the caller closes them (see #with_files)
    CONTENT_TYPES = { "pdf" => "application/pdf", "tif" => "image/tiff", "jpg" => "image/jpeg" }.freeze

    # The registry's name for a document's file type (jpg, pdf, tif), or nil when it takes no such file.
    # RegistrationDetails#problems refuses a pick that returns nil, so nothing is sent mislabelled.
    def self.extension(document)
      ext = File.extname(document.file&.original_filename.to_s).delete(".").downcase
      ext = { "jpeg" => "jpg", "tiff" => "tif" }.fetch(ext, ext)
      ext if CONTENT_TYPES.key?(ext)
    end

    # The signed declaration sent with a registration, when the fund uploaded one
    def self.declaration_for(investor_kyc)
      Document.where(owner: investor_kyc, owner_tag: DECLARATION_TAG).order(id: :desc).first
    end

    def with_files
      opened = file_entries.to_h do |entry|
        io = StringIO.new(entry[:document].file.read)
        io.define_singleton_method(:original_filename) { entry[:name] }
        # HTTParty sends an object as a file part only when it has a path
        io.define_singleton_method(:path) { entry[:name] }
        content_type = CONTENT_TYPES.fetch(File.extname(entry[:name]).delete("."), "image/jpeg")
        io.define_singleton_method(:content_type) { content_type }
        [entry[:name], io]
      end
      yield opened
    ensure
      file_entries.each { |entry| entry[:document].file.rewind if entry[:document].file.respond_to?(:rewind) }
    end

    def payload
      body = {
        account_type: "NORMAL",
        ovd_matching_details: { dob: true, name: true, gender: true, photo: true },
        personal_details: personal_details,
        id_details: id_details,
        image_details: file_entries.map { |entry| { reference_id: entry[:name], image_file_name: entry[:name], type: entry[:type] } }
      }
      body[:is_update_operation] = true if update?
      body[:ckyc_no] = identity.ckyc_number if update?
      body
    end

    # What is kept on the submission: the payload with PII masked (Ckyc::Client.redact)
    def snapshot
      Ckyc::Client.redact(payload.as_json).merge("files" => file_entries.map { |e| { "name" => e[:name], "type" => e[:type], "bytes" => e[:document].file&.size } })
    end

    private

    def personal_details
      d = details
      relation = d.relation_flag == "SPOUSE" ? "spouse" : "father"
      officer = d.officer || {}
      fields = {
        prefix: d.prefix, first_name: d.first_name, middle_name: d.middle_name, last_name: d.last_name,
        father_spouse_flag: d.relation_flag == "SPOUSE" ? "Spouse" : "Father",
        "#{relation}_first_name": d.relation_first_name, "#{relation}_last_name": d.relation_last_name,
        mother_first_name: d.mother_first_name, mother_last_name: d.mother_last_name,
        gender: d.gender, dob: investor_kyc.birth_date&.strftime("%d-%m-%Y"),
        pan: identity.pan, pan_verified: true,
        residential_status: "RESIDENT", nationality: "IN",
        disability_flag: false,
        mobile_isd_code: d.mobile.present? ? "91" : nil, mobile_no: d.mobile.to_s.gsub(/\D/, "").last(10).presence, email: d.email,
        dec_date: (d.declaration_date || Time.zone.today).strftime("%d-%m-%Y"), dec_place: d.declaration_place,
        kyc_ver_date: (d.declaration_date || Time.zone.today).strftime("%d-%m-%Y"), kyc_document_type: d.kyc_mode,
        kyc_name: officer["name"], kyc_desig: officer["designation"], kyc_emp_code: officer["emp_code"],
        kyc_emp_ckyc_id: officer["ckyc_id"], kyc_branch: investor_kyc.entity.ckyc_connection&.branch_code
      }
      fields.merge!(address("perm"))
      fields[:address_as_per_ovd_address_match_with_ovd_match_type] = "EXACT_MATCH"
      if d.perm_current_same
        fields[:perm_current_same] = "Y"
      else
        fields[:perm_current_same] = "N"
        fields.merge!(address("curr"))
        fields[:curr_poa_type] = OVD.dig(d.poa_type, 0)
      end
      fields.compact_blank.merge(pan_verified: true, disability_flag: false)
    end

    def address(kind)
      {
        "#{kind}_address_line1": details["#{kind}_line1"], "#{kind}_address_line2": details["#{kind}_line2"],
        "#{kind}_address_line3": details["#{kind}_line3"], "#{kind}_address_city": details["#{kind}_city"],
        "#{kind}_address_dist": details["#{kind}_district"], "#{kind}_address_state": details["#{kind}_state"],
        "#{kind}_address_country": "IN", "#{kind}_address_pincode": details["#{kind}_pincode"]
      }
    end

    def id_details
      letter = OVD.dig(details.poa_type, 0)
      return [] if letter.nil?

      number = details.poa_number.to_s.gsub(/\s+/, "")
      # Only the last 4 digits of an Aadhaar number are ever sent or kept
      number = number.last(4) if details.poa_type == "AADHAAR"
      [{ type: letter, id_no: number, ver_status: "CERTIFIED_COPY_VERIFIED_WITH_ORIGINAL_OVD" }]
    end

    def extension(document) = self.class.extension(document) || "jpg"
  end
end
