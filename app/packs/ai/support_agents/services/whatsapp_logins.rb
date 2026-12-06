# frozen_string_literal: true

# Who is writing on WhatsApp: every login (user) whose profile carries the sender's number
# (openspec/changes/whatsapp-assistant-trust, card ②).
#
# One person can have several logins on one phone — two emails, a family office and their own name — and that
# is normal (design D2). They are pooled: the WhatsApp assistant offers what any of them may use. Only logins
# whose own WhatsApp switch (users.whatsapp_enabled) is on count, because chatting on WhatsApp is the user
# reaching their own data, like signing in on the web (design D1). The investor access's WhatsApp setting is
# not read here: that one governs notices.
#
#   on_number("919876543210")
#     → all:     [priya@kumarfo.com, priya.sharma@gmail.com]   every login on the number, by id
#       enabled: [priya@kumarfo.com]                            those with WhatsApp on (E2: the other is off)
#
# @see WhatsappAgentJob
# @see WhatsappChatDispatcher
module WhatsappLogins
  Logins = Data.define(:all, :enabled) do
    def ids = enabled.map(&:id)
  end

  module_function

  # @param wa_id [String] the sender's number as WATI sends it: country code then the 10-digit phone
  # @return [Logins]
  def on_number(wa_id)
    phone, call_code = split(wa_id)
    # D11 — one lookup on index_users_on_call_code_and_phone
    all = User.where(call_code:, phone:).order(:id).to_a
    # H1, E1, E2 — the user's own switch decides; filtered in Ruby, no second query
    Logins.new(all:, enabled: all.select(&:whatsapp_enabled?))
  end

  # @return [Array(String, String)] the 10-digit phone and the country code ("919876543210" → "9876543210", "91")
  def split(wa_id)
    wa_id = wa_id.to_s
    [wa_id[-10..], wa_id[..-11]]
  end
end
