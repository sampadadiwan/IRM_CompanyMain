# frozen_string_literal: true

# Emails that arrived but are on no record yet: the person picks where each one belongs.
# Filing, moving and deleting are IncomingEmailsController's; this is only the list.
# Design: openspec/changes/smart-email-filing/design.md#-needs-filing
class NeedsFilingController < ApplicationController
  # GET /needs_filing
  # E10 — Edge case: an employee sees only the emails they sent in
  # E13 — Edge case: nothing is waiting
  def index
    authorize IncomingEmail, :needs_filing?
    @bread_crumbs = { Stakeholders: investors_path, 'Needs Filing': nil }

    waiting = policy_scope(IncomingEmail, policy_scope_class: IncomingEmailPolicy::NeedsFilingScope)
    @pagy, @incoming_emails = pagy(waiting.includes(:sender_user).order(id: :desc))
    # Suggested records and file counts for the whole page at once, not per row
    @suggestions = helpers.visible_suggestions(@incoming_emails)
    @file_counts = helpers.incoming_email_file_counts(@incoming_emails)
  end
end
