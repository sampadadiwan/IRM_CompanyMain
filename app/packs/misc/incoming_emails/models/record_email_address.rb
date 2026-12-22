# frozen_string_literal: true

# One record's private email address: kyc-23-x7k2m9qd4t@<our domain>. Mail to it is saved on the record,
# whoever sends it, so the random code is the permission (design.md, D4).
# Replaced addresses are kept with retired_at: mail to them waits in Needs Filing and suggests the record.
class RecordEmailAddress < ApplicationRecord
  # Letters and digits that are not mistaken for one another when read out (no 0/o, 1/l/i, u/v)
  CODE_ALPHABET = %w[a b c d e f g h j k m n p q r s t w x y z 2 3 4 5 6 7 8 9].freeze
  CODE_LENGTH = 12

  belongs_to :entity
  belongs_to :owner, polymorphic: true
  attr_readonly :entity_id, :owner_type, :owner_id, :local_part

  validates :local_part, presence: true, uniqueness: true, length: { maximum: 60 }
  # The record must be the firm's own
  validate(on: :create) { validate_parent_in_own_firm(:owner) }

  scope :in_use, -> { where(retired_at: nil) }

  # The record's address, made the first time someone asks for it
  def self.for(record)
    current(record) || record.with_lock { current(record) || create_for(record) }
  end

  # E20 — Edge case: a new address; the old one stops filing at once
  #   openspec/changes/smart-email-filing/business-rules.md#4-record-addresses--phase-3
  def self.replace!(record)
    record.with_lock do
      in_use.where(owner_key(record)).find_each { |address| address.update!(retired_at: Time.current) }
      create_for(record)
    end
  end

  def full_address
    "#{local_part}@#{EmailFiling.domain}"
  end

  def self.current(record)
    in_use.where(owner_key(record)).order(:id).last
  end

  def self.create_for(record)
    word = EmailFiling::RECORD_TYPES.fetch(EmailFiling.type_of(record))
    code = Array.new(CODE_LENGTH) { CODE_ALPHABET.sample(random: SecureRandom) }.join
    create!(entity_id: record.entity_id, owner: record, local_part: "#{word}-#{record.id}-#{code}")
  end

  # KYCs are STI: always the base class name, as polymorphic owners are stored
  def self.owner_key(record)
    { owner_type: record.class.base_class.name, owner_id: record.id }
  end
  private_class_method :current, :create_for, :owner_key
end
