# frozen_string_literal: true

# The name in a firm's filing address ("acme" in acme@prod.caphive.app): what is allowed, and whose it is.
# Kept in entity_settings.mailbox, which may still hold a full address from before; both are recognised.
class FirmFilingName
  FORMAT = /\A[a-z0-9][a-z0-9._-]*[a-z0-9]\z/
  # Names other mail systems or CapHive use
  RESERVED = %w[admin abuse postmaster mailer-daemon noreply no-reply support root webmaster security].freeze

  # Why this name can't be used, or nil when it can.
  # X2 — Error case: taken by a firm, by a deal, only digits, or shaped like a record's address
  #   openspec/changes/smart-email-filing/business-rules.md#1-receiving-and-matching--phase-1
  def self.problem(name, entity_id:)
    return "may use only letters, numbers, dots, hyphens and underscores (at least 2)" unless name.match?(FORMAT)
    # A deal's own address is its number unless someone changed it
    return "can't be only numbers: those addresses belong to deals" if name.match?(/\A\d+\z/)
    # kyc-23-x7k2m9qd4t and individual_kyc.23 name one record, not a firm
    return "looks like the address of a single record" if name.match?(record_shape)
    return "is reserved, please choose another" if RESERVED.include?(name)
    return "is already used by a deal" if DealIngestAddress.for_lookup(name).exists?
    return "is already used by another firm" if taken?(name, entity_id)

    nil
  end

  # The firm behind each address, as { address => entity }. Two firms holding the same old value can't be
  # told apart, so that address finds nobody rather than the wrong firm.
  def self.firms_for(addresses)
    # Both stored forms: the name alone for our own domain, and the old full address for any domain
    names = addresses.index_with { |address| own_name(address) }
    settings = EntitySetting.where(mailbox: (addresses + names.values).compact_blank.uniq).includes(:entity).to_a
    by_value = settings.group_by { |setting| setting.mailbox.downcase }

    addresses.each_with_object({}) do |address, found|
      firms = [address, names[address]].compact.flat_map { |value| by_value.fetch(value, []) }.filter_map(&:entity).uniq
      Rails.logger.warn "[EmailFiling] a filing address is set on #{firms.size} firms: not routed" if firms.size > 1
      found[address] = firms.first if firms.one?
    end
  end

  # "acme" out of acme@<our domain>; nil for any other domain
  def self.own_name(address)
    name, domain = address.split("@", 2)
    name if domain == EmailFiling.domain
  end

  def self.record_shape
    prefixes = EmailFiling::RECORD_TYPES.values.join("|")
    /\A(?:(?:#{prefixes})-\d+-.*|[a-z_]+\.\d+)\z/
  end

  def self.taken?(name, entity_id)
    EntitySetting.where(mailbox: [name, "#{name}@#{EmailFiling.domain}"]).where.not(entity_id:).exists?
  end
  private_class_method :record_shape, :taken?
end
