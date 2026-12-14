# frozen_string_literal: true

# Records every in-app alert broadcast during a scenario, as { user_id:, level:, message: }.
#
# Job notices and blocked-send alerts are broadcast from an UNSAVED UserAlert (the message can be longer than the
# 255-char user_alerts.message column), so they never reach the table and can only be asserted by catching the
# broadcast. One shared spy instead of per-step stubs: once a module is prepended to UserAlert (it can't be undone),
# RSpec refuses `allow_any_instance_of(UserAlert).to receive(:broadcast)` ("defined on a prepended module"), so a
# prepend in one step file broke every any_instance stub of broadcast in the others.
module UserAlertSpy
  mattr_accessor :sent, default: []

  def broadcast
    # Record first, then broadcast as normal (the real method returns early when there's no user_id)
    UserAlertSpy.sent << { user_id:, level:, message: message.to_s }
    super
  end
end

UserAlert.prepend(UserAlertSpy) unless UserAlert <= UserAlertSpy

# A fresh list per scenario; steps keep a reference to it (it is appended to in place, never reassigned)
Before { UserAlertSpy.sent = [] }
