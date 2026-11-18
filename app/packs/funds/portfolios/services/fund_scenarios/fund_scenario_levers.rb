# Maps an assumption kind to its lever class. Each lever implements
#   apply(state)  - change a FundScenarioState
#   summary       - one plain-language line ("Sell 100% at 3.2× cost")
#   validate      - add errors to the assumption
module FundScenarioLevers
  CLASSES = {
    "revalue" => "FundScenarioRevalueLever",
    "exit" => "FundScenarioExitLever",
    "follow_on" => "FundScenarioFollowOnLever",
    "write_off" => "FundScenarioWriteOffLever",
    "distribute" => "FundScenarioDistributeLever"
  }.freeze

  def self.for(assumption)
    CLASSES.fetch(assumption.kind).constantize.new(assumption)
  end

  def self.validate(assumption)
    self.for(assumption).validate
  end
end
