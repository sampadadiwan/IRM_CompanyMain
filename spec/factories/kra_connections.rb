FactoryBot.define do
  factory :kra_connection do
    entity
    environment { "live" }
    status { "connected" }
    username { "webuser" }
    pos_code { "POS0001" }
    password { "made-up-password" }
    api_key { "made-up-api-key" }
    aes_key { Base64.strict_encode64("made-up-aes-key-for-test") }
    server_ip { entity.ckyc_connection&.server_ip || "10.200.#{(entity.id / 250) % 250}.#{(entity.id % 250) + 1}" }
  end
end
