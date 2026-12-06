# frozen_string_literal: true

# Chat with the WhatsApp assistants from a terminal, without WATI or a phone (whatsapp-assistant-flow).
#
# Messages go through WhatsappAgentJob exactly as WATI's webhook delivers them — the logins on USER_ID's
# number, the STOP and WhatsApp-off replies, sessions, menus, held questions, real LLM answers and WhatsApp
# formatting — but every WATI send is printed here instead of being sent. Buttons and lists are shown
# numbered: type the number or the title to "tap". USER_ID only picks the number: every login on it takes part
# (whatsapp-assistant-trust, design D2).
#
#   bin/rails whatsapp:chat USER_ID=49                      # interactive; Ctrl-D or "exit" to stop
#   bin/rails whatsapp:chat USER_ID=49 MESSAGE="What is my commitment?"   # one message, then exit
#   bin/rails whatsapp:chat USER_ID=49 RESET=1              # start from a fresh conversation
#
# Development only: it writes chat sessions to the database and calls the LLM with the entity's key.
namespace :whatsapp do
  desc "Chat with the WhatsApp assistants from USER_ID's number, printing replies instead of sending them"
  task chat: :environment do
    abort "whatsapp:chat runs in development only" unless Rails.env.development?

    user = User.find_by(id: ENV.fetch("USER_ID", nil)) || abort("Set USER_ID to an existing user's id")
    wa_id = user.phone_with_call_code
    abort "User #{user.id} has no phone number" if user.phone.blank?

    # Every WATI send prints the message as the phone would show it
    printer = Module.new do
      def send_session_message(params, **)
        WhatsappChatPrinter.text(params[:message])
        "{}"
      end

      def send_interactive_buttons(params, **)
        WhatsappChatPrinter.choices(params[:body], params[:buttons].pluck(:text))
        true
      end

      def send_interactive_list(params, **)
        WhatsappChatPrinter.choices(params[:body], params[:rows].map { |row| [row[:title], row[:description]].compact.join(" — ") },
                                    button: params[:button_text])
        true
      end
    end
    WhatsappGeneralNotification.singleton_class.prepend(printer)

    # RESET=1 — end any open WhatsApp conversation so the next message starts a new one
    if ENV["RESET"].present?
      login_ids = WhatsappLogins.on_number(wa_id).all.map(&:id)
      AgentChatSession.where(analyst_id: login_ids, channel: "whatsapp", status: "active").find_each { |session| session.update!(status: "resolved") }
    end

    say = lambda do |text|
      puts "\n\e[36m#{user.first_name} ▸ #{text}\e[0m"
      # The webhook's own payload shape (see WhatsappAgentJob); a fresh id each time, so dedupe lets it through
      payload = { eventType: "message", owner: false, waId: wa_id, text:, type: "text",
                  id: SecureRandom.hex(8), conversationId: "simulator" }
      WhatsappAgentJob.new.perform(payload.to_json)
    end

    if ENV["MESSAGE"].present?
      say.call(ENV.fetch("MESSAGE"))
    else
      puts "Chatting from #{user.first_name}'s number (...#{wa_id.last(4)}). Type a message; \"exit\" or Ctrl-D to stop."
      while (line = $stdin.gets)
        text = line.chomp
        break if text == "exit"

        say.call(text)
      end
    end
  end
end

# Prints the bot's side of the simulated chat
module WhatsappChatPrinter
  # WhatsApp's *bold* and _italic_ as terminal bold / italic, so the formatting can be judged
  def self.styled(text)
    text.to_s.gsub(/\*([^*\n]+)\*/, "\e[1m\\1\e[22m").gsub(/(?<![\w])_([^_\n]+)_(?![\w])/, "\e[3m\\1\e[23m")
  end

  def self.text(body)
    puts "\n\e[32mBot ◂\e[0m (#{body.to_s.length} chars)\n#{styled(body)}"
  end

  def self.choices(body, titles, button: nil)
    text(body)
    puts "  [#{button}]" if button
    titles.each_with_index { |title, i| puts "  #{i + 1}) [ #{title} ]" }
  end
end
