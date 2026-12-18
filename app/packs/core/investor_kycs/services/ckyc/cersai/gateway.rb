module Ckyc
  module Cersai
    # Runs one CKYC 1.0 step against CERSAI for a fund's connection: takes the request number, seals and signs
    # the request, posts it, checks and opens the answer and translates it (design ③-⑧).
    #
    # #last_exchange is what belongs in the KYC's call log for the step: never the XML, the session key, the
    # signature, the OTP or anything encrypted (H16).
    #
    # Above each call is an example of CERSAI's answer, after its signature is checked and its PID decrypted, as
    # seen on the testbed (made-up values, some empty tags left out). A refusal or a message comes instead of the
    # PID, unencrypted, as <ERROR>...</ERROR>.
    class Gateway
      attr_reader :last_exchange

      def initialize(connection)
        @connection = connection
      end

      # POST /Search/ckycverificationservice/verify
      #
      # An individual:
      #   <PID_DATA>
      #     <SearchResponsePID>
      #       <CKYC_NO>XXXXXXXXXX1234</CKYC_NO>
      #       <CKYC_REFERENCE_ID>INABCD12345678</CKYC_REFERENCE_ID>
      #       <NAME>Mr RAVI KUMAR</NAME>
      #       <FATHERS_NAME>MR ANIL KUMAR</FATHERS_NAME>
      #       <AGE>33</AGE>
      #       <MOB_CODE>+91</MOB_CODE>
      #       <MOB_NUM>XXXXXX2345</MOB_NUM>
      #       <IMAGE_TYPE>jpg</IMAGE_TYPE>
      #       <PHOTO>(base64)</PHOTO>
      #       <KYC_DATE>11-12-2026</KYC_DATE>
      #       <UPDATED_DATE>11-12-2026</UPDATED_DATE>
      #       <ID_LIST>
      #         <ID><TYPE>E</TYPE><STATUS>03</STATUS></ID>
      #       </ID_LIST>
      #       <REMARKS/>
      #     </SearchResponsePID>
      #   </PID_DATA>
      #
      # A company or other entity has no father or photo, and has these:
      #       <NAME>LAKEVIEW TRADERS LLP</NAME>
      #       <CONSTITUTION_TYPE>J-Limited Liability Partnership</CONSTITUTION_TYPE>
      #       <PLACE_OF_INCORPORATION>MUMBAI</PLACE_OF_INCORPORATION>
      def search(pan:)
        call(:search, "search", new_number, { pan: }, "id_type" => "PAN", "id_no" => pan) { |result| Translator.search(result) }
      end

      # Asks for the record's download with the mobile the user typed, which makes CERSAI send the OTP
      #
      # POST /Search/ckycverificationservice/download
      # Success comes in the ERROR tag, with no PID:
      #   <CKYC_DOWNLOAD_RESPONSE>
      #     <HEADER>...</HEADER>
      #     <CKYC_INQ>
      #       <ERROR>OTP has been sent to the registered mobile numberXXXXXX2345</ERROR>
      #     </CKYC_INQ>
      #     <Signature>...</Signature>
      #   </CKYC_DOWNLOAD_RESPONSE>
      def request_otp(reference_id:, mobile:)
        number = new_number
        call(:request_otp, "send_otp", number, { reference_id:, mobile: }, "ckyc_id" => reference_id, "mobile" => mobile) do |result|
          Translator.otp(result, number)
        end
      end

      # request_id: the number of the download that asked for the OTP. CERSAI wants that header again (E11).
      #
      # POST /Search/ckycverificationservice/ValidateOTP
      # An individual's record:
      #   <PID_DATA>
      #     <PERSONAL_DETAILS>
      #       <CONSTI_TYPE>01</CONSTI_TYPE>
      #       <ACC_TYPE>01</ACC_TYPE>
      #       <CKYC_NO>10000000001234</CKYC_NO>
      #       <CKYC_REFERENCE_ID>INABCD12345678</CKYC_REFERENCE_ID>
      #       <PREFIX>Mr</PREFIX>
      #       <FNAME>RAVI</FNAME>
      #       <MNAME/>
      #       <LNAME>KUMAR</LNAME>
      #       <FULLNAME>Mr RAVI KUMAR</FULLNAME>
      #       <FATHERSPOUSE_FLAG>01</FATHERSPOUSE_FLAG>
      #       <FATHER_FULLNAME>MR ANIL KUMAR</FATHER_FULLNAME>
      #       <GENDER>M</GENDER>
      #       <DOB>15-04-1990</DOB>
      #       <PAN>ABCDE1234F</PAN>
      #       <RESI_STATUS>01</RESI_STATUS>
      #       <PERM_LINE1>12 Lake View</PERM_LINE1>
      #       <PERM_CITY>MUMBAI</PERM_CITY>
      #       <PERM_DIST>Mumbai Suburban</PERM_DIST>
      #       <PERM_STATE>MH</PERM_STATE>
      #       <PERM_COUNTRY>IN</PERM_COUNTRY>
      #       <PERM_PIN>400053</PERM_PIN>
      #       <PERM_CORRES_SAMEFLAG>Y</PERM_CORRES_SAMEFLAG>
      #       <CORRES_LINE1>12 Lake View</CORRES_LINE1>
      #       ... CORRES_* mirrors PERM_*
      #       <MOB_CODE>+91</MOB_CODE>
      #       <MOB_NUM>9820012345</MOB_NUM>
      #       <EMAIL>ravi.kumar@example.com</EMAIL>
      #       <KYC_DATE>11-12-2026</KYC_DATE>
      #       <NUM_IDENTITY>1</NUM_IDENTITY>
      #       <NUM_RELATED>0</NUM_RELATED>
      #       <NUM_IMAGES>2</NUM_IMAGES>
      #     </PERSONAL_DETAILS>
      #     <IDENTITY_DETAILS>
      #       <IDENTITY>
      #         <SEQUENCE_NO>1</SEQUENCE_NO>
      #         <IDENT_TYPE>E</IDENT_TYPE>
      #         <IDENT_NUM>XXXXXXXX1234</IDENT_NUM>
      #         <IDVER_STATUS>02</IDVER_STATUS>
      #       </IDENTITY>
      #     </IDENTITY_DETAILS>
      #     <RELATED_PERSON_DETAILS/>
      #     <IMAGE_DETAILS>
      #       <IMAGE>
      #         <SEQUENCE_NO>1</SEQUENCE_NO>
      #         <IMAGE_TYPE>jpg</IMAGE_TYPE>
      #         <IMAGE_CODE>02</IMAGE_CODE>          02 photograph, 03 PAN card, 04 Aadhaar, ...
      #         <BRANCH_CODE>BR001</BRANCH_CODE>
      #         <IMAGE_DATA>(base64)</IMAGE_DATA>
      #       </IMAGE>
      #     </IMAGE_DETAILS>
      #   </PID_DATA>
      def validate_otp(request_id:, otp:)
        call(:validate_otp, "download", request_id.to_s, { otp: }, {}) { |result| Translator.download(result) }
      end

      # E12: a resend is an OTP validation with an empty OTP, on the same number
      #
      # POST /Search/ckycverificationservice/ValidateOTP
      # Answered in the ERROR tag. Not seen on the testbed yet; this is the wording from CERSAI's document:
      #   <ERROR>OTP re-sent successfully to registered Mobile number XXXXXX2345. Remaining attempts= 2</ERROR>
      def resend_otp(request_id:)
        call(:resend_otp, "resend_otp", request_id.to_s, {}, {}) { |result| Translator.download(result) }
      end

      # A company's record: no OTP, CERSAI checks the date of incorporation instead
      #
      # POST /Search/ckycverificationservice/download
      #   <PID_DATA>
      #     <PERSONAL_DETAILS>
      #       <CONSTI_TYPE>J</CONSTI_TYPE>
      #       <CKYC_NO>70000000001234</CKYC_NO>
      #       <CKYC_REFERENCE_ID>LEABCD12345678</CKYC_REFERENCE_ID>
      #       <FULLNAME>LAKEVIEW TRADERS LLP</FULLNAME>
      #       <DOB>14-06-2011</DOB>                  the date of incorporation
      #       <PLACE_INC>MUMBAI</PLACE_INC>
      #       <DATE_COMM_BUS>01-07-2011</DATE_COMM_BUS>
      #       <COUN_INC>IN</COUN_INC>
      #       <TIN_GST>27AAACL1234K1Z5</TIN_GST>
      #       <TIN_COUN>IN</TIN_COUN>
      #       <PAN>AAACL1234K</PAN>
      #       ... PERM_* and CORRES_* as for an individual
      #       <MOB_CODE1>+91</MOB_CODE1>
      #       <MOB_NUM1>9820012345</MOB_NUM1>
      #       <EMAIL>office@example.com</EMAIL>
      #       <NUM_IDENTITY>1</NUM_IDENTITY>
      #       <NUM_RELATED>1</NUM_RELATED>
      #       <NUM_IMAGES>1</NUM_IMAGES>
      #     </PERSONAL_DETAILS>
      #     <IDENTITY_DETAILS>
      #       <IDENTITY>
      #         <SEQUENCE_NO>1</SEQUENCE_NO>
      #         <IDENT_TYPE>02</IDENT_TYPE>
      #         <IDENT_NUM>AAA-1234</IDENT_NUM>      the LLPIN here
      #         <IDVER_STATUS/>
      #       </IDENTITY>
      #     </IDENTITY_DETAILS>
      #     <RELATED_PERSON_DETAILS>
      #       <RELATED_PERSON>
      #         <SEQUENCE_NO>1</SEQUENCE_NO>
      #         <REL_TYPE>08</REL_TYPE>
      #         <PREFIX>Ms</PREFIX>
      #         <FNAME>MEERA</FNAME>
      #         <LNAME>SHAH</LNAME>
      #         <FATHER_FNAME>ARUN</FATHER_FNAME>
      #         <FATHER_LNAME>SHAH</FATHER_LNAME>
      #         <DOB>03-04-1980</DOB>
      #         <GENDER>F</GENDER>
      #         <NATIONALITY>IN</NATIONALITY>
      #         <PAN>AAAPS1234C</PAN>
      #         <ADD_LINE1>7 Hill Road</ADD_LINE1>
      #         <ADD_CITY>MUMBAI</ADD_CITY>
      #         <ADD_STATE>MH</ADD_STATE>
      #         <ADD_COUNTRY>IN</ADD_COUNTRY>
      #         <ADD_PIN>400050</ADD_PIN>
      #         ... CORRES_ADD_* likewise
      #         <PHOTO_DATA/>
      #         <PERM_POI_DATA/>
      #         <PROOF_OF_POSSESSION_OF_AADHAAR>XXXXXXXX1234</PROOF_OF_POSSESSION_OF_AADHAAR>
      #         <DIN/>
      #       </RELATED_PERSON>
      #     </RELATED_PERSON_DETAILS>
      #     <IMAGE_DETAILS>
      #       <IMAGE>
      #         <SEQUENCE_NO>1</SEQUENCE_NO>
      #         <IMAGE_TYPE>pdf</IMAGE_TYPE>
      #         <IMAGE_CODE>19</IMAGE_CODE>          19 certificate of incorporation
      #         <IMAGE_DATA>(base64)</IMAGE_DATA>
      #       </IMAGE>
      #     </IMAGE_DETAILS>
      #   </PID_DATA>
      def download_business(reference_id:, incorporated_on:)
        call(:download_business, "download_business", new_number, { reference_id:, incorporated_on: },
             "ckyc_id" => reference_id, "date_of_incorporation" => incorporated_on&.strftime("%d-%m-%Y")) { |result| Translator.download(result) }
      end

      private

      attr_reader :connection

      def new_number
        connection.next_request_number!
      end

      def call(operation, step, number, pid, request)
        @last_exchange = { "step" => step, "request_number" => number, "fi_code" => connection.fi_code }.merge(request)
        log = ExchangeLog.new(connection_id: connection.id, step:, number:)
        result = exchange(operation, number, pid, log)
        yield result
      rescue KycVerify::RegistryUnavailable => e
        Rails.logger.warn("ckyc_direct.#{e.reason} connection_id=#{connection.id} step=#{step} request_number=#{number} #{e.message}")
        raise
      end

      def exchange(operation, number, pid, log)
        registry = Registry.for(connection.environment)
        url = registry.url(operation)
        key = connection.signing_key
        log.write("request", "#{url} #{pid.merge(pid.key?(:otp) ? { otp: '[masked]' } : {}).to_json}")
        xml = Request.build(operation:, fi_code: connection.fi_code, number:, pid:, signing_key: key, cersai_cert: registry.certificate)
        log.write("request_xml", xml)
        body = Transport.post(url, xml, server_ip: connection.server_ip) { |status, answer| log.write("response_xml", "HTTP #{status} #{answer}") }
        Response.read(body, cersai_cert: registry.certificate, private_key: key).tap do |result|
          log.write("response", result.pid_doc ? result.pid_doc.to_xml : "ERROR #{result.error_text}")
        end
      end
    end
  end
end
