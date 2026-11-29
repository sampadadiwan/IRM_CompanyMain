# A row of pill-shaped steps with icons for multi-screen / multi-page flows: done steps are green with a
# check, the current one is highlighted (aria-current="step"), later ones are outlined.
#   render StepPills.new(steps: [[:details, "Details", "ti-id"], [:review, "Review", "ti-checks"]], current: :review)
#   render StepPills.new(steps:, current:, variant: :tabs)   # tabs with an underline
# Used by the CKYC/KRA lookup screens and the KYC form wizard.
class StepPills < ViewComponent::Base
  STATE_CLASSES = {
    done: "bg-success-subtle text-success-emphasis",
    current: "bg-primary",
    todo: "bg-white text-secondary border"
  }.freeze

  # steps: [[key, label, tabler icon class, optional tooltip], ...]; current: the key of the current step
  # variant: :pills (pills with arrows) or :tabs (icon over label, current step underlined - KYC form wizard)
  def initialize(steps:, current:, testid: "step-pills", label: "Steps", variant: :pills)
    super()
    @variant = variant
    @steps = steps
    @current_index = steps.index { |key, _, _| key == current } || 0
    @testid = testid
    @label = label
  end

  def state_for(index)
    if index < @current_index then :done
    elsif index == @current_index then :current
    else :todo
    end
  end
end
