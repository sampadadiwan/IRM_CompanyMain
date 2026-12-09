# frozen_string_literal: true

# ⑤ Bank template writer — fills the bank's own Excel/CSV bulk-payment template. Arrives with phase 3 (task 3.4).
class BankTemplateWriter
  class Unreadable < StandardError; end

  def write(**)
    raise Unreadable, "Bank template files are not available yet"
  end
end
