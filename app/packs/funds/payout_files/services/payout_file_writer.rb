# frozen_string_literal: true

# ⑤ Picks the writer for a format: NACHA or the bank's own template (phase 3).
# openspec/changes/distribution-payout-files/design.md (card ⑤)
module PayoutFileWriter
  module_function

  def for(format)
    format.nacha? ? NachaFileWriter.new : BankTemplateWriter.new
  end

  # Security item 14 — the name is built from parameterized titles and the number, never from params
  def file_name(distribution, batch_number, extension)
    "#{distribution.fund.name.parameterize}-#{distribution.title.parameterize}-batch-#{batch_number}.#{extension}"
  end
end
