# What the KYC page's "CKYC registry" card shows (design ⑨): the person's status, a "What's next"
# line for each status (E46), and the actions this user may take on this KYC. Everything comes from
# the identity and its current submission, so every KYC sharing the identity agrees (H22, E35).
module Ckyc
  class Panel
    WHATS_NEXT = {
      not_verified: "Verify the KYC, then register it with CKYC.",
      details_needed: "Complete the CKYC details, then register.",
      not_registered: "Register with CKYC to create the investor's CKYC record.",
      # The first send runs in the background a moment after the click
      sending: "CapHive is sending it to the CKYC service now. Refresh in a minute.",
      waiting_to_send: "CapHive keeps trying to send it while the CKYC service is unreachable. Nothing to do.",
      submitted: "The registry is checking it. You'll be notified when it answers.",
      awaiting_decision: "The registry found possible duplicates. Review them before the deadline.",
      registered: "Nothing to do. Use Update CKYC record when the investor's details change.",
      rejected: "Fix what the registry said, then resubmit.",
      failed: "Check the details, then resubmit.",
      non_individual: Ckyc::Submit::NON_INDIVIDUAL_MESSAGE,
      no_pan: "Add a PAN to the KYC first.",
      foreign_pan: "CKYC needs an Indian PAN on the KYC (like ABCDE1234F)."
    }.freeze

    BADGES = {
      registered: "bg-success-subtle text-success", submitted: "bg-info-subtle text-info", waiting_to_send: "bg-info-subtle text-info",
      awaiting_decision: "bg-warning-subtle text-warning", rejected: "bg-danger-subtle text-danger", failed: "bg-danger-subtle text-danger"
    }.freeze

    attr_reader :investor_kyc, :user, :policy

    def initialize(investor_kyc, user, policy)
      @investor_kyc = investor_kyc
      @user = user
      @policy = policy
    end

    def visible?
      investor_kyc.entity.permissions.enable_ckyc? && investor_kyc.entity.ckyc_connection.present?
    end

    # A KYC saved before CKYC 2.0 may not be linked yet: Ckyc::Submit links it on Register
    def identity
      return @identity if defined?(@identity)

      @identity = investor_kyc.ckyc_identity_found
    end

    def submission = identity&.current_submission
    def investor? = user.nil? || user.curr_role_investor?

    def status
      @status ||= if identity&.submission_in_progress || (%w[rejected failed].include?(submission&.status) && !identity.registered?)
                    submission.status.to_sym
                  elsif identity&.registered? then :registered
                  elsif investor_kyc.non_individual? then :non_individual
                  elsif investor_kyc.PAN.blank? then :no_pan
                  elsif !investor_kyc.ckyc_pan? then :foreign_pan
                  else :not_registered
                  end
    end

    def label
      case status
      when :registered then submission&.status == "updated" && !from_other_kyc? ? "Updated" : "Registered"
      when :non_individual, :no_pan, :foreign_pan, :not_registered then "Not registered"
      when :waiting_to_send then sending? ? "Sending to CKYC" : CkycSubmission::LABELS.fetch("waiting_to_send")
      else CkycSubmission::LABELS.fetch(status.to_s)
      end
    end

    def badge_class = BADGES.fetch(status, "bg-secondary-subtle text-secondary")

    # The submission came from another KYC of the same person (H22, E35)
    def from_other_kyc?
      submission.present? && submission.investor_kyc_id != investor_kyc.id
    end

    # "Registered via KYC: Sourav Kumar" / "Submitted from KYC: Sourav Kumar · Awaiting registry"
    def source_line
      return unless from_other_kyc?

      name = submission.investor_kyc.full_name
      if status == :registered && submission.status.in?(%w[registered updated]) then "Registered via KYC: #{name}"
      elsif submission.in_progress? then "Submitted from KYC: #{name} · #{label.sub('Submitted · ', '')}"
      end
    end

    # X20: what an investor sees while the fund's team works on it
    def investor_line
      if status == :registered then "CKYC #{identity.ckyc_number}"
      elsif %i[submitted waiting_to_send awaiting_decision].include?(status) then "Under review by #{investor_kyc.entity.name}"
      else label
      end
    end

    def show_matches_link?
      can_act? && status == :awaiting_decision
    end

    def decision_line
      return unless status == :awaiting_decision && submission.decision_deadline_on

      "Decide by #{I18n.l(submission.decision_deadline_on)}"
    end

    def submitted_line
      return unless submission&.in_progress? && !from_other_kyc?

      by = submission.submitted_by&.full_name.presence || "CapHive"
      "Sent #{I18n.l(submission.created_at.to_date)} by #{by}"
    end

    def whats_next
      key = status
      if key == :not_registered
        key = if !investor_kyc.verified then :not_verified
              elsif !details.ready? then :details_needed
              else :not_registered
              end
      end
      key = :sending if key == :waiting_to_send && sending?
      WHATS_NEXT.fetch(key)
    end

    # Not tried yet: the send job hasn't run (as opposed to a send that failed and will be retried)
    def sending?
      status == :waiting_to_send && submission&.attempts.to_i.zero?
    end

    def details
      @details ||= Ckyc::RegistrationDetails.for(investor_kyc)
    end

    # ── Actions (fund users who can verify; never on another KYC's in-progress submission) ──

    def can_act? = !investor? && policy.ckyc_register?

    def register_label
      return unless can_act? && investor_kyc.verified && !identity&.registered?
      return unless investor_kyc.ckyc_pan? && %i[not_registered rejected failed].include?(status) && details.ready?

      { not_registered: "Register with CKYC", rejected: "Fix and resubmit", failed: "Resubmit" }.fetch(status)
    end

    def show_update? = can_act? && status == :registered && investor_kyc.individual?

    def show_details_link?
      !investor? && policy.ckyc_details? && !investor_kyc.non_individual? && investor_kyc.ckyc_pan? &&
        %i[not_registered rejected failed registered].include?(status)
    end
  end
end
