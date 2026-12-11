# frozen_string_literal: true

# Faker's `unique` generators remember every value they have handed out for the life of the process.
# Scenarios start from an empty database, so uniqueness only has to hold within one scenario: clearing
# the pool here keeps a long worker from ever exhausting it (Faker::UniqueGenerator::RetryLimitExceeded).
Before { Faker::UniqueGenerator.clear }
