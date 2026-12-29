# frozen_string_literal: true

# Where an email goes, from the addresses it was sent to: one route per place it must be saved.
#   :record  — a record's own address: file it there (H9)
#   :firm    — a firm's address: FirmEmailMatch looks for the record (H1)
#   :waiting — we know the firm but the address can't be trusted to name the record (E20, E21)
# An address nobody uses gives no route (X3).
# Design: openspec/changes/smart-email-filing/design.md#-read-the-address
class InboundEmailRoute
  Route = Struct.new(:kind, :entity, :owner, :reason, :suggested, :address, keyword_init: true)

  OLD_STYLE = /\A(?<type>[a-z_]+)\.(?<id>\d+)\z/

  def self.for(email)
    new(email.recipients).routes
  end

  # Whether one of these addresses belongs to a firm or a record, which then wins over a deal that
  # later took the same name (D5)
  def self.known?(addresses)
    FirmFilingName.firms_for(addresses).any? || record_addresses(addresses).any?
  end

  def self.record_addresses(addresses)
    names = addresses.filter_map { |address| FirmFilingName.own_name(address) }
    return [] if names.empty?

    RecordEmailAddress.where(local_part: names).includes(:entity, :owner).to_a
  end

  def initialize(addresses)
    @addresses = addresses
  end

  def routes
    found = record_routes + firm_routes + old_style_routes

    # One firm at a time: the most exact address decides. A record address beats the firm's address, which
    # beats an old one, so an email CC'd to both a KYC and the firm is saved once, on the KYC.
    found.group_by(&:entity).flat_map do |_entity, routes|
      records = routes.select { |route| route.kind == :record }
      next records if records.any?

      firm = routes.find { |route| route.kind == :firm }
      next [firm] if firm

      # Several old addresses are one email in the list, suggesting each record
      waiting = routes.first
      waiting.suggested = routes.flat_map(&:suggested).compact.uniq
      [waiting]
    end
  end

  private

  # E19 — an email to two records' addresses is filed on both
  def record_routes
    self.class.record_addresses(@addresses).filter_map do |record_address|
      next if record_address.entity.nil?

      if record_address.owner.nil?
        # The record was deleted since: keep the email, let a person decide
        waiting(record_address.entity, "record_gone", nil, record_address.full_address)
      elsif EmailFiling.merged_away?(record_address.owner)
        # E34 — which stakeholder it was merged into is not recorded: a person decides
        waiting(record_address.entity, "old_address", nil, record_address.full_address)
      elsif record_address.retired_at?
        # E20 — Edge case: a replaced address no longer files, but still says which record it was
        waiting(record_address.entity, "old_address", record_address.owner, record_address.full_address)
      else
        Route.new(kind: :record, entity: record_address.entity, owner: record_address.owner, reason: "record_address",
                  suggested: [], address: record_address.full_address)
      end
    end
  end

  def firm_routes
    FirmFilingName.firms_for(@addresses).map do |address, entity|
      Route.new(kind: :firm, entity:, suggested: [], address:)
    end
  end

  # E21 — Edge case: individual_kyc.23@… can be guessed, so it never files by itself any more
  def old_style_routes
    @addresses.filter_map do |address|
      parts = FirmFilingName.own_name(address)&.match(OLD_STYLE)
      owner = parts && old_style_owner(parts[:type], parts[:id])
      waiting(owner.entity, "old_address", owner, address) if owner&.entity
    end
  end

  # H2-3: the address names the class, so only models that take incoming email may be resolved, never an
  # arbitrary constant — docs/security/security_review_2026_10.md#h2--sendgrid-inbound-email
  def old_style_owner(type, id)
    owner_class = type.camelize.safe_constantize
    return nil unless owner_class.is_a?(Class) && owner_class < ApplicationRecord && owner_class.include?(WithIncomingEmail)

    owner_class.find_by(id:)
  end

  def waiting(entity, reason, owner, address)
    Route.new(kind: :waiting, entity:, reason:, suggested: [owner].compact, address:)
  end
end
