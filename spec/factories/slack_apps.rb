FactoryBot.define do
  factory :slack_app do
    entity

    trait :with_keys do
      client_id { "4829301746.7712093384" }
      client_secret { "3f9a1c7e5b2d8f6a0c4e9b1d7f3a5c8e" }
      signing_secret { "8e1f4a7c0d3b6e9f2a5c8d1e4b7a0f3c" }
      saved_at { 1.hour.ago.change(usec: 0) }
    end
  end
end
