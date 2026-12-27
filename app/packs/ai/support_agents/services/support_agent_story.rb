# What one agent run did, what came out of it and what is left for a person: the card at the top of an agent's page
# (support_agents/_agent_story). Any agent can use it. Build one from what the run saved, then render it:
#
#   story = SupportAgentStory.new(agent_name: "KYC Extractor", result: "3 documents read, 1 needs you.", todo: "Check the PAN card.")
#   story.done("Read the documents", "3 files, 7 pages.").skipped("Asked AI", "Every field was found without it.")
#   render "support_agents/agent_story", story:
#
# Plain text only: the card escapes it. LoanAgentStoryHelper is a full example.
class SupportAgentStory
  Step = Struct.new(:state, :title, :text, keyword_init: true)

  attr_reader :agent_name, :result, :todo, :steps

  # @param result [String] what came out, in one sentence
  # @param todo [String, nil] what a person does next; nil shows nothing
  def initialize(agent_name:, result:, todo: nil)
    @agent_name = agent_name
    @result = result
    @todo = todo
    @steps = []
  end

  # It did this
  def done(title, text) = add(:done, title, text)
  # There was no need to
  def skipped(title, text) = add(:skipped, title, text)
  # It couldn't, or something was left out: the text says what that means for the reader
  def problem(title, text) = add(:problem, title, text)

  private

  def add(state, title, text)
    @steps << Step.new(state:, title:, text:)
    self
  end
end
