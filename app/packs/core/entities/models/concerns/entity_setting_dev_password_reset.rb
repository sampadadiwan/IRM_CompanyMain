# frozen_string_literal: true

# The development-restore reset, extended into EntitySetting (EntitySetting.disable_all, step 4 of
# docs/operations/prod_restore.md). Moved out of entity_setting.rb unchanged so the Support Assistant's code copy
# can leave it out: it names the root users and the reset password (support-assistant security fixes F3, X66).
# The file name says "password", so SupportConsoleCodeArchive's name rule drops it from that copy.
module EntitySettingDevPasswordReset
  # Run after restoring a production dump for development (docs/operations/prod_restore.md, step 4): sandbox mode,
  # 2FA and WhatsApp off, root passwords reset. With scrub_pii: true it also — P1, OWASP review 2026-11 — replaces
  # every investor's personal data (PAN, bank account, date of birth, KYC provider responses, identity custom
  # fields, and the same values in history) using DevPiiScrubber. Without it the restored copy keeps real values.
  #
  # Runs under Chewy.strategy(:bypass): saving the root users below fires Chewy's search-index callbacks, and Chewy
  # refuses with Chewy::UndefinedUpdateStrategy unless a strategy is declared. The Rails console declares one, a
  # `rails runner` script doesn't (that is how the 2026-11-09 run on the 33066 copy failed). :bypass skips
  # re-indexing, which is right for a restored copy: its Elasticsearch isn't production's and may not be running.
  # The PII scrub is unaffected either way (raw SQL, no callbacks).
  def disable_all(reset: false, scrub_pii: false)
    return unless development_copy?

    Chewy.strategy(:bypass) do
      EntitySetting.update_all(sandbox: true)
      # update_all skips TwoFactorAuthenticatable#clear_two_factor_method_when_disabled, so
      # forget the method explicitly or a dev user re-enabling 2FA lands on a code screen
      # with no secret.
      User.update_all(whatsapp_enabled: false, two_factor_enabled: false,
                      two_factor_mode: nil, otp_secret: nil, consumed_timestep: nil)

      root_emails = ["admin@altx.com", "admin@caphive.us"]

      root_emails.each do |email|
        root = User.find_by email: email
        if root.present?
          root.password = "password"
          root.save
        end
      end

      if reset
        User.find_each do |u|
          u.password = "password"
          u.save
        end
      end

      # P1 — scrub investors' personal data in this restored copy (guards itself: local development DB only)
      DevPiiScrubber.new.call if scrub_pii
    end
  end

  # Whether this process runs against a development copy (disable_all acts only then). Its own method so tests can
  # say "this is a development copy" without stubbing Rails.env for the whole scenario.
  def development_copy?
    Rails.env.development?
  end
end
