# frozen_string_literal: true

# "Email to this record" in the breadcrumb "+" menu: a record's private email address, in a popup.
#   GET  /record_email_address?owner_type=&owner_id=  the address, made the first time it is asked for
#   POST /record_email_address                        a new address; the old one stops filing
# Design: openspec/changes/smart-email-filing/design.md (D4)
class RecordEmailAddressesController < ApplicationController
  layout -> { turbo_frame_request? ? false : "modernize" }

  before_action :set_owner

  # H9 — Happy path: show the record's address
  #   openspec/changes/smart-email-filing/business-rules.md#4-record-addresses--phase-3
  def show
    # The first view creates the address: a write inside a GET, which runs on the read-only connection, so it is
    # made on the writer (as the calendar feed's token)
    @address = ActiveRecord::Base.connected_to(role: :writing) { RecordEmailAddress.for(@owner) }
    @replaced = params[:replaced].present?
  end

  # E20 — Edge case: replace the address, then show the new one in the same popup
  def create
    RecordEmailAddress.replace!(@owner)
    redirect_to record_email_address_path(owner_type: EmailFiling.type_of(@owner), owner_id: @owner.id, replaced: 1), status: :see_other
  end

  private

  # X9 — Error case: another firm's record, one this user can't see, or an investor's own is refused, before any
  # address exists. An unknown type, or a site with filing switched off, is a 404.
  def set_owner
    raise ActiveRecord::RecordNotFound unless EmailFiling.enabled?

    @owner = EmailFiling.find_record(params[:owner_type], params[:owner_id]) || raise(ActiveRecord::RecordNotFound)
    authorize RecordEmailAddress.new(entity_id: @owner.entity_id, owner: @owner)
  end
end
