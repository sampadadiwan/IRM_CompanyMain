# iOS-style toggles (custom/scaffolds.scss .ios-toggle, e.g. the document form's switches) hide the real
# checkbox at 1px under the slider, so Playwright can't click it and `check('id')` times out. Turn one on
# by clicking its switch instead - only when it is off, so this is as idempotent as `check`.
#
# Under rack_test the switch click does nothing: Capybara's RackTest click_label flips the label's FIRST
# `.//input`, and `form.check_box` writes its hidden "0" input before the checkbox, so the hidden input is
# the one it picks (and it is not checkable). rack_test has no CSS, so the box itself is settable there.
module IosToggleHelpers
  def toggle_on(id)
    box = find("##{id}", visible: :all)
    # Already on: nothing to do, like `check`
    return if box.checked?

    # rack_test sets the checkbox directly; a real browser clicks the visible switch
    rack_test_driver? ? box.set(true) : find("label.ios-toggle:has(##{id})").click
  end

  # The other direction, as idempotent as `uncheck`
  def toggle_off(id)
    box = find("##{id}", visible: :all)
    # Already off: nothing to do, like `uncheck`
    return unless box.checked?

    rack_test_driver? ? box.set(false) : find("label.ios-toggle:has(##{id})").click
  end

  # On or off from a boolean, e.g. a key=value table's "approved=false"
  def set_toggle(id, on)
    on ? toggle_on(id) : toggle_off(id)
  end

  private

  # Whether the current scenario runs without a browser (@rack_test)
  def rack_test_driver?
    page.driver.is_a?(Capybara::RackTest::Driver)
  end
end
World(IosToggleHelpers)
