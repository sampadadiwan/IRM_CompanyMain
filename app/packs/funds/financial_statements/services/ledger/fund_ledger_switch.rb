# ① Switches a fund's ledger on or off (Trailblazer operation).
#   on:  FundLedgerSwitchCheck must be ready (go-live, no locked set after it, system accounts, rules, approved opening
#        balance, no conflicts); on failure ctx[:blockers] / ctx[:check] say why (X2–X4, E5)
#   off: always allowed; locked statements keep their frozen copy, setup and journals are kept (E14)
# Same state again is a no-op success with no notification (E13). The change is audited (FundLedgerSetting).
# Notifications go out after the transaction (H5).
# Worked examples H5, E5, E13, E14, X2–X4 — openspec/changes/fund-ledger-derived/business-rules.md#1-availability-mode-and-switch-on--phase-1
class FundLedgerSwitch < Trailblazer::Operation
  step :load_setting
  step :already_there?, Output(:failure) => End(:success)
  step :checks
  step :save
  step :notify

  def load_setting(ctx, fund:, **)
    ctx[:setting] = FundLedgerSetting.find_or_initialize_by(fund_id: fund.id) { |s| s.entity_id = fund.entity_id }
  end

  # E13: a second click (or a second tab) finds the fund already in the requested state → nothing to do
  def already_there?(ctx, setting:, on:, **)
    # Review #7: switching off a fund that was never on (no row yet) is also nothing to do
    ctx[:noop] = setting.enabled == on
    !ctx[:noop]
  end

  # Switching off needs no checks; switching on needs every blocker cleared
  def checks(ctx, fund:, setting:, on:, **)
    return true unless on

    check = FundLedgerSwitchCheck.new(fund, setting)
    ctx[:check] = check
    ctx[:blockers] = check.blockers
    ctx[:blockers].empty?
  end

  def save(ctx, setting:, on:, **)
    # A new setting row has nothing to lock yet
    return save_setting(ctx, setting, on) unless setting.persisted?

    saved = true
    setting.with_lock do
      # Re-read under the lock: another request may have switched it meanwhile (E13)
      if setting.enabled == on
        ctx[:noop] = true
      else
        saved = save_setting(ctx, setting, on)
      end
    end
    saved
  end

  def notify(ctx, setting:, on:, user:, **)
    # H5: after commit; a no-op switch (E13) never reaches here
    FundLedgerNotices.switched(setting, user, on:) unless ctx[:noop]
    true
  end

  private

  def save_setting(ctx, setting, on)
    setting.enabled = on
    return true if setting.save

    ctx[:blockers] = setting.errors.full_messages
    false
  end
end
