class DocumentSender
  def self.send(document, _user_id, custom_notification_id)
    # If the document is subject to approval and is approved only then send it
    if (document.subject_to_approval? && document.approved) || !document.subject_to_approval?
      # Resolve recipients once: notification_recipients walks every access right and runs a
      # policy per contact, so evaluating it for present? and again for each doubled the cost.
      #
      # [user, investor] pairs, not bare users: one email per access right, each carrying that
      # stakeholder's own cc addresses. A contact who represents three stakeholders in this
      # fund gets three emails, cc'd differently - see
      # docs/modules/notifications/document_notification_cc_resolution.md.
      recipients = document.notification_recipients

      # Visibility for committed stakeholders no access right reaches. Logged here at send time
      # rather than inside notification_recipients, so the "who gets emailed" preview does not
      # claim people were skipped when nothing is being sent.
      document.log_commitments_without_access(recipients.map { |_user, investor| investor&.id })

      # Stop the whole send before fanning out if anything it would attach is too big.
      # DocumentMailer#send_document attaches the document itself, and send_mail adds the
      # CustomNotification's own documents on top, so both count toward the one email.
      # (attachment_names contributes nothing here - custom_notification_documents_owner is
      # the Document, which has no `documents` association.) Raising matches the existing
      # guards below; both callers already turn it into operator-visible feedback.
      # Resolved the same way DocumentMailer#set_document does, so the preflight counts the
      # same CustomNotification documents the send will attach. find_by(id: nil) would return
      # nil and quietly miss them whenever no explicit id was passed.
      custom_notification = document.entity.custom_notification("send_document", custom_notification_id:)
      attachable = [document] + (custom_notification ? custom_notification.documents.to_a : [])
      oversize = NotificationAttachmentPreflight.error_message(attachable, context: "Cannot send #{document.name}")
      raise StandardError, oversize if oversize

      if recipients.present?
        recipients.each do |user, investor|
          # investor_id is what lets ApplicationMailer#setup_cc find this stakeholder's
          # InvestorAccess#cc, and what scopes the commitment cc lookup in
          # DocumentNotifier#commitment_ccs to their commitments in this fund.
          DocumentNotifier.with(record: document,
                                entity_id: document.entity_id,
                                email_method: "send_document",
                                investor_id: investor&.id,
                                custom_notification_id:).deliver(user)
        rescue StandardError => e
          msg = "Error sending #{document.name} to #{user.email} #{e.message}"
          Rails.logger.error(msg)
          raise StandardError, msg
        end
      else
        msg = "No users to send #{document.name} #{document.id} to"
        # A topic-filtered document (e.g. on a commitment) can have contacts who are all subscribed to other
        # topics only: say so, or the fund user goes looking for missing access rights instead
        if (topic = document.notification_topic)
          msg += ". Only contacts with no Notification Topics, or with #{topic} in them, receive this document"
        end
        Rails.logger.error(msg)
        raise StandardError, msg
      end

    else
      msg = "Document #{document.name} is not approved" unless document.approved
      msg = "Document #{document.name} does not belong to KYC or Commitment" unless %w[InvestorKyc CapitalCommitment IndivdualKyc NonIndivdualKyc].include?(document.owner_type)
      Rails.logger.error(msg)
      raise StandardError, msg
    end
  end
end
