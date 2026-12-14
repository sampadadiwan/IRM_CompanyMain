# Starts a CKYC registration or update from a KYC (design ⑧). Checks everything a fund user can fix
# first, then - under a lock on the person's identity, so a double click or a second KYC with the same
# PAN can't start another (E34, E35) - creates the submission and queues CkycSubmitJob.
#
#   result = Ckyc::Submit.new(investor_kyc, user).call            # registration
#   result = Ckyc::Submit.new(investor_kyc, user, kind: "update").call
#   result.ok? / result.message / result.submission
module Ckyc
  class Submit
    Result = Data.define(:ok, :message, :submission) do
      def ok? = ok
    end

    NON_INDIVIDUAL_MESSAGE = "Registering companies, trusts and other entities is not available yet".freeze
    IN_PROGRESS_MESSAGE = "A CKYC submission for this person is already in progress.".freeze

    attr_reader :investor_kyc, :user, :kind

    def initialize(investor_kyc, user, kind: "registration")
      @investor_kyc = investor_kyc
      @user = user
      @kind = kind.to_s
    end

    def call
      # A KYC saved before CKYC 2.0 gets its identity now (this is a POST)
      investor_kyc.ckyc_identity!
      problem = blocking_problem
      return failure(problem) if problem

      payload = Ckyc::RegistrationPayload.new(investor_kyc, kind:)
      return failure(Ckyc::RegistrationPayload::TOO_LARGE_MESSAGE) if payload.too_large?

      submission = create_submission(payload)
      return failure(IN_PROGRESS_MESSAGE) if submission.nil?

      CkycSubmitJob.perform_later(submission.id)
      Result.new(true, "Submitted to CKYC. The registry usually answers within a few hours; you'll be notified.", submission)
    end

    # Why this KYC can't be sent now, or nil (also used by the panel to hide the button)
    def blocking_problem
      identity = investor_kyc.ckyc_identity_found
      return NON_INDIVIDUAL_MESSAGE if investor_kyc.non_individual?
      return "Verify the KYC before registering it with CKYC." unless investor_kyc.verified
      return "Add a PAN to the KYC first." if investor_kyc.PAN.blank?
      return "CKYC needs an Indian PAN on the KYC (like ABCDE1234F)." unless investor_kyc.ckyc_pan?
      return Ckyc::NotUsable::MESSAGE unless investor_kyc.entity.ckyc_connection&.usable?
      return IN_PROGRESS_MESSAGE if identity&.submission_in_progress
      return "This person already has CKYC number #{identity.ckyc_number}." if kind == "registration" && identity&.registered?
      return "This person has no CKYC number to update yet." if kind == "update" && !identity&.registered?

      details = Ckyc::RegistrationDetails.for(investor_kyc)
      "Complete the CKYC details first: #{details.problems.join('; ')}." unless details.ready?
    end

    private

    def create_submission(payload)
      identity = investor_kyc.ckyc_identity
      identity.with_lock do
        next nil if identity.submission_in_progress

        submission = CkycSubmission.create!(entity_id: investor_kyc.entity_id, ckyc_identity: identity, investor_kyc:, kind:,
                                            status: "waiting_to_send", submitted_by: user, request_snapshot: payload.snapshot,
                                            # picked up by the poll if the first send never runs or dies
                                            next_poll_at: 5.minutes.from_now)
        identity.update!(current_submission_id: submission.id, ckyc_status: "waiting_to_send")
        submission
      end
    end

    def failure(message) = Result.new(false, message, nil)
  end
end
