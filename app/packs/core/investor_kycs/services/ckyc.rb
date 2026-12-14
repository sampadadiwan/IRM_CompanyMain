# Which CKYC this server runs (openspec/changes/restore-ckyc-1-0, design ①, D1).
# CKYC 1.0 (Digio v1.3, PAN + typed mobile + OTP) is the live one. CKYC 2.0 (the per-fund hosted service,
# Ckyc::Lookup and friends) stays in the code, dark, and runs only on a server with CKYC_VERSION=2.
# H1 unset runs 1.0; E1, E2 any other value runs 1.0; E3 "2" runs 2.0.
module Ckyc
  # Read on every call (no memo) so a Cucumber hook can flip it within a run.
  # config/initializers/sidekiq.rb repeats this rule, as it runs before the app is loaded.
  def self.v2?
    ENV["CKYC_VERSION"].to_s.strip == "2"
  end
end
