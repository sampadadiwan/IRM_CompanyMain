# One acknowledgement checkbox of a US SPV as one investing entity answered it: the exact words, who and when
# (us-spv-investor-onboarding, design card ⑧). Asked once for each SPV, whatever declaration is reused. Append-only.
class SpvAcknowledgement < ApplicationRecord
  belongs_to :entity
  belongs_to :fund, -> { with_deleted }, inverse_of: false
  belongs_to :investor_kyc
  belongs_to :answered_by, class_name: "User"

  before_validation :copy_from_kyc, on: :create

  validates :text, presence: true, length: { maximum: DeclarationWording::TEXT_LIMIT }

  # A row is evidence: never changed once written
  def readonly?
    persisted?
  end

  class << self
    # The checkboxes still to show, given the answers so far: one never answered, or required and not agreed to (it was
    # optional then). Changed words are a new checkbox (E32)
    # @param rows [Array<SpvAcknowledgement>] the answers of one investing entity in one SPV
    def open(checkboxes, rows)
      agreed, declined = rows.partition(&:agreed).map { |list| list.to_set(&:text_digest) }
      checkboxes.reject do |box|
        digest = DeclarationWording.text_digest(box["text"])
        agreed.include?(digest) || (!box["required"] && declined.include?(digest))
      end
    end

    # H19, X13 — records every open checkbox at once. ticked: digests of the ticked ones.
    # @return [String, nil] why nothing was recorded
    def answer(fund:, investor_kyc:, user:, checkboxes:, ticked:)
      missed = checkboxes.any? { |box| box["required"] && ticked.exclude?(DeclarationWording.text_digest(box["text"])) }
      return "Tick every required statement to go on" if missed

      transaction do
        checkboxes.each do |box|
          digest = DeclarationWording.text_digest(box["text"])
          create!(fund:, investor_kyc:, answered_by: user, answered_at: Time.current, text: box["text"], text_digest: digest,
                  required: box["required"], agreed: ticked.include?(digest))
        end
      end
      nil
    rescue ActiveRecord::RecordNotUnique
      # A double click: the first one recorded them all
      nil
    end
  end

  private

  def copy_from_kyc
    self.entity_id = investor_kyc.entity_id if investor_kyc
  end
end
