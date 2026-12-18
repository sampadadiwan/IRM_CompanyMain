# frozen_string_literal: true

require "erb"

# Renders the system instruction (config/jarvis_instruction.md.erb) for one user: first name, firm name, today's date
# and the fixed rules. It carries no data. The names are user-editable text, so they are flattened to one short line
# before they go into the instruction (no newline can start a new "rule").
module JarvisInstruction
  TEMPLATE = Rails.root.join("app/packs/ai/jarvis/config/jarvis_instruction.md.erb")
  NAME_MAX = 60

  module_function

  # @param user [User]
  # @param entity [Entity]
  # @param page_ref [SupportAssistantPageRef, nil] the page the user is on, already re-checked as the user (JarvisPageContext)
  # @return [String]
  def render(user:, entity:, page_ref: nil)
    ERB.new(File.read(TEMPLATE), trim_mode: "-").result_with_hash(
      first_name: line(user.first_name), firm_name: line(entity.name),
      today: I18n.l(Time.zone.today),
      page: JarvisPageContext.instruction_for(page_ref, first_name: line(user.first_name))
    )
  end

  def line(text)
    text.to_s.gsub(/[[:cntrl:]]+/, " ").squish.truncate(NAME_MAX)
  end
end
