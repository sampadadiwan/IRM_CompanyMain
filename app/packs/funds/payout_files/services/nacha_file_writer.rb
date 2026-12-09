# frozen_string_literal: true

# ⑤ Writes a NACHA (US ACH) file: 94-character lines, record types 1 / 5 / 6 / 8 / 9, padded with lines of 9s to a
# multiple of 10. One ACH batch per SEC code — PPD for individuals, CCD for everyone else — each optionally balanced by
# a debit (code 27) to the fund's own account. Pure: rows and settings in, bytes out; no database, no clock (now: is
# passed in).
# openspec/changes/distribution-payout-files/design.md (card ⑤ "NACHA layout")
# Worked examples H13, H14, E43–E53 — openspec/changes/distribution-payout-files/business-rules.md
class NachaFileWriter
  LINE = 94
  CREDIT_CODES = { checking: "22", savings: "32" }.freeze
  OFFSET_DEBIT_CODE = "27"
  CONTENT_TYPE = "text/plain"

  # rows: [PayoutEligibility::ReadyRow]; format: PayoutFileFormat; effective_date: Date; now: Time
  def write(rows:, format:, effective_date:, batch_number:, distribution:, now:)
    @format = format
    @odfi = format.bank_routing_number.first(8)
    @trace = 0
    lines = [file_header(now)]
    batches = []

    # H13, E46, E47 — PPD (individuals) first, then CCD; a SEC code with no rows writes no batch
    %w[PPD CCD].each do |sec|
      sec_rows = rows.select { |row| row.sec_code == sec }
      next if sec_rows.empty?

      batch = write_batch(sec, sec_rows, effective_date, batches.size + 1)
      batches << batch
      lines.concat(batch[:lines])
    end

    lines << file_control(batches, lines.size + 1)
    # H14, E50, E51 — lines of 9s up to a multiple of 10
    lines << ("9" * LINE) while (lines.size % 10).nonzero?

    { bytes: "#{lines.join("\n")}\n", file_name: PayoutFileWriter.file_name(distribution, batch_number, "ach"), content_type: CONTENT_TYPE }
  end

  private

  def write_batch(sec, rows, effective_date, number)
    entries = rows.map { |row| entry(CREDIT_CODES.fetch(row.account_type_code), row.routing, row.account, row.amount_cents, row.folio_id, row.investing_entity) }
    credit = rows.sum(&:amount_cents)
    debit = 0
    # E48 — the balancing debit to the fund's own account, equal to the batch's credits. One entry carries at most
    # 10 digits of cents, so a larger batch is balanced by several debits (E89)
    if @format.offset_debit
      remaining = credit
      while remaining.positive?
        part = [remaining, PayoutEligibility::NACHA_MAX_CENTS].min
        entries << entry(OFFSET_DEBIT_CODE, @format.bank_routing_number, @format.offset_account_number, part, "OFFSET", @format.company_name)
        remaining -= part
      end
      debit = credit
    end
    service_class = @format.offset_debit ? "200" : "220"
    hash = entries.sum { |e| e[:rdfi].to_i } % 10_000_000_000

    lines = [batch_header(service_class, sec, effective_date, number)] + entries.pluck(:line)
    lines << batch_control(service_class, entries.size, hash, debit, credit, number)
    { lines:, entries: entries.size, hash:, debit:, credit: }
  end

  # 1 — file header
  def file_header(now)
    line("1", "01", " #{@format.bank_routing_number}", @format.company_id.to_s.rjust(10), now.strftime("%y%m%d"),
         now.strftime("%H%M"), "A", "094", "10", "1", text(@format.bank_name, 23), text(@format.company_name, 23), " " * 8)
  end

  # 5 — batch header
  def batch_header(service_class, sec, effective_date, number)
    line("5", service_class, text(@format.company_name, 16), " " * 20, @format.company_id.to_s.ljust(10), sec,
         text(@format.entry_description, 10), " " * 6, effective_date.strftime("%y%m%d"), " " * 3, "1", @odfi,
         number.to_s.rjust(7, "0"))
  end

  # 6 — entry detail; trace numbers run across the whole file in entry order (E53)
  def entry(code, routing, account, cents, id, name)
    @trace += 1
    rdfi = routing.first(8)
    line_text = line("6", code, rdfi, routing[8], account.to_s.ljust(17).first(17), cents.to_s.rjust(10, "0"),
                     text(id, 15), text(name, 22), "  ", "0", "#{@odfi}#{@trace.to_s.rjust(7, '0')}")
    { line: line_text, rdfi: }
  end

  # 8 — batch control
  def batch_control(service_class, count, hash, debit, credit, number)
    line("8", service_class, count.to_s.rjust(6, "0"), hash.to_s.rjust(10, "0"), debit.to_s.rjust(12, "0"),
         credit.to_s.rjust(12, "0"), @format.company_id.to_s.ljust(10), " " * 19, " " * 6, @odfi, number.to_s.rjust(7, "0"))
  end

  # 9 — file control; block count includes the padding lines
  def file_control(batches, records)
    blocks = (records / 10.0).ceil
    hash = batches.sum { |b| b[:hash] } % 10_000_000_000
    line("9", batches.size.to_s.rjust(6, "0"), blocks.to_s.rjust(6, "0"), batches.sum { |b| b[:entries] }.to_s.rjust(8, "0"),
         hash.to_s.rjust(10, "0"), batches.sum { |b| b[:debit] }.to_s.rjust(12, "0"),
         batches.sum { |b| b[:credit] }.to_s.rjust(12, "0"), " " * 39)
  end

  # E44, E45, E52 — upper case, accents dropped, only characters banks accept, cut and padded to the width
  def text(value, width)
    I18n.transliterate(value.to_s).upcase.gsub(%r{[^A-Z0-9 .,&'/()-]}, "").first(width).ljust(width)
  end

  def line(*fields)
    out = fields.join
    # The message never carries the line itself: it holds account numbers
    raise ArgumentError, "NACHA record #{out[0]} is #{out.size} characters, not #{LINE}" unless out.size == LINE

    out
  end
end
