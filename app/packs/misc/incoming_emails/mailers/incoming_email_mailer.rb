# frozen_string_literal: true

# "Filed: ..." / "Needs filing: ...", to the staff member who sent an email in (smart-email-filing mock 4).
# H7, H8, E17 — openspec/changes/smart-email-filing/business-rules.md#3-confirmations--phase-2
class IncomingEmailMailer < ApplicationMailer
  helper IncomingEmailHelper

  def confirmation
    # 1. The firm's own email only; the recipient is the verified sender (setup_defaults), and no one is copied
    @incoming_email = IncomingEmail.find_by!(id: params[:incoming_email_id], entity_id: @entity.id)
    @cc = nil
    @reply_to = nil

    # 2. What it says: the record it is on, or why it waits, naming only records this person may see (E17)
    @file_count = Document.where(owner_type: "IncomingEmail", owner_id: @incoming_email.id).count
    @suggested = helpers.visible_suggestions([@incoming_email], user: @user)[@incoming_email.id]

    # 3. Links open CapHive, where the person signs in; nothing changes from the email itself
    @view_url = incoming_email_url(@incoming_email, **site)
    @move_url = move_form_incoming_email_url(@incoming_email, **site)

    # 4. Marked automatic, so an out-of-office or another system does not answer it
    headers["Auto-Submitted"] = "auto-generated"
    headers["X-Auto-Response-Suppress"] = "All"
    send_mail(subject: "#{@incoming_email.waiting? ? 'Needs filing' : 'Filed'}: #{short_subject}".truncate(200))
  end

  private

  # "Signed KYC form", without the Fwd: / Re: in front
  def short_subject
    @incoming_email.subject.to_s.sub(/\A(\s*(fwd?|re)\s*:\s*)+/i, "").presence || "(no subject)"
  end

  # The firm's own sub-domain when it has a safe one, else the main site (as IntegrationMailer)
  def site
    base = URI.parse(ENV.fetch("BASE_URL", "http://localhost:3000"))
    sub_domain = @entity.safe_sub_domain
    { host: sub_domain ? "#{sub_domain}.#{ENV.fetch('DOMAIN', base.host)}" : base.host, protocol: base.scheme, port: base.port }
  end

  def helpers = ApplicationController.helpers
end
