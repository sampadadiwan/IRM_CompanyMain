# Steps for features/funds/evergreen/dealing_coverage.feature (2026-12-08 coverage review, EVG-COV-1..5).
# Reuses the evergreen Given-steps (fund, folios, NAVs, orders) and the UI steps for confirm / undo / mark paid.
# Requests a screen never offers (another investor's cancel, a confirm by a read-only user) are sent FROM
# THE BROWSER the way a tampered page would: a form built in the signed-in page and submitted, so the
# request carries the real session cookie and CSRF token and lands on whatever page the app redirects to.

module EvergreenCoverageSteps
  # Submit a hand-made form from the current browser page and wait for the response page to load
  def evgcov_browser_post(path, params = {}, verb: "post")
    # Any signed-in page carries the CSRF meta tag; the home page is always reachable
    evergreen_visit("/") unless page.has_css?("meta[name='csrf-token']", visible: false, wait: 0)
    fields = params.merge("_method" => verb).to_a
    page.execute_script(<<~JS)
      (function () {
        // A marker that disappears once the browser has navigated to the response
        var marker = document.createElement("div");
        marker.id = "evgcov_pending";
        document.body.appendChild(marker);
        var form = document.createElement("form");
        form.method = "post";
        form.action = #{path.to_json};
        var token = document.querySelector("meta[name=csrf-token]");
        var pairs = #{fields.to_json};
        if (token) { pairs.push(["authenticity_token", token.content]); }
        pairs.forEach(function (pair) {
          var input = document.createElement("input");
          input.type = "hidden"; input.name = pair[0]; input.value = pair[1];
          form.appendChild(input);
        });
        document.body.appendChild(form);
        // form.submit() skips Turbo's submit listener: a plain full-page POST, like a tampered form
        form.submit();
      })();
    JS
    expect(page).to have_no_css("#evgcov_pending", wait: 20)
  end

  # Add hidden fields to the order form on the screen (an investor tampering with the page)
  def evgcov_add_hidden_order_fields(values)
    page.execute_script(<<~JS)
      (function () {
        var form = document.getElementById("order_form");
        #{values.to_a.to_json}.forEach(function (pair) {
          var input = document.createElement("input");
          input.type = "hidden"; input.name = "dealing_order[" + pair[0] + "]"; input.value = pair[1];
          form.appendChild(input);
        });
      })();
    JS
  end
end
World(EvergreenCoverageSteps)

# ---- Fills and orders ----

# EVG-COV-1: a fill's units (8 dp as stored), amount and the NAV per unit it was priced at
Then('the evergreen coverage fill of {string} on {string} should be {string} units for {string} at NAV per unit {string}') do |name, date, units, amount, nav|
  fill = evergreen_fill_of(name, date).reload
  expect(fill.units.to_d.round(8)).to eq(units.delete(",").to_d)
  expect((fill.amount_cents.to_d / 100).round(2)).to eq(amount.delete(",").to_d)
  expect((fill.nav_per_unit_cents.to_d / 100).round(2)).to eq(nav.delete(",").to_d)
end

# EVG-COV-1, -4: what a fill left over for a later dealing date
Then('the evergreen coverage fill of {string} on {string} should carry {string} units') do |name, date, units|
  fill = evergreen_fill_of(name, date).reload
  expect(fill.carried_units.to_d.round(8)).to eq(units.delete(",").to_d)
end

# EVG-COV-1: every fill of the investor's latest order, across dealing dates, adds up to what was asked
Then('the evergreen coverage fills of the order of {string} should total {string} in {int} fills') do |name, amount, count|
  fills = evergreen_order_of(name).reload.dealing_fills
  expect(fills.count).to eq(count)
  expect((fills.sum(:amount_cents).to_d / 100).round(2)).to eq(amount.delete(",").to_d)
end

# ---- Early-redemption fee ledger (EVG-COV-2) ----

Then('folio {string} should have {int} early-redemption fee entr(y)(ies) totalling {string}') do |folio, count, amount|
  cc = @fund.capital_commitments.find_by!(folio_id: folio)
  entries = AccountEntry.where(fund_id: @fund.id, capital_commitment_id: cc.id, name: DealingSettlement::FEE_ENTRY_NAME)
  expect(entries.count).to eq(count)
  expect((entries.sum(:amount_cents).to_d / 100).round(2)).to eq(amount.delete(",").to_d)
end

# Every redemption payment row of the folio, in any settlement (an undone settlement must leave none behind)
Then('folio {string} should have {int} redemption payment row(s)') do |folio, count|
  cc = @fund.capital_commitments.find_by!(folio_id: folio)
  expect(CapitalDistributionPayment.where(fund_id: @fund.id, capital_commitment_id: cc.id).count).to eq(count)
end

# ---- Requests sent from the browser (EVG-COV-3, -5) ----

When('the signed-in user sends a cancel for the order of {string} from the browser') do |name|
  @evgcov_order = evergreen_order_of(name)
  evgcov_browser_post(cancel_evergreen_order_path(@fund, @evgcov_order), {}, verb: "patch")
end

When('the signed-in user sends a confirm for dealing date {string} from the browser') do |date|
  dd = evergreen_dealing_date(date)
  # The real preview hash, so only the user's rights can stop the confirm (not a stale-preview refusal)
  evgcov_browser_post(confirm_evergreen_dealing_date_path(@fund, dd), { "preview_hash" => DealingPricer.preview(dd).hash_key })
end

When('the signed-in user sends mark paid for the redemption of {string} on {string} from the browser') do |name, date|
  fill = evergreen_fill_of(name, date)
  evgcov_browser_post(mark_paid_evergreen_dealing_date_fill_path(@fund, fill.dealing_date, fill),
                      { "payment_date" => Time.zone.today.iso8601, "reference" => "UTR-EVGCOV" })
end

Then('the order of {string} should still be pending and not cancelled') do |name|
  order = evergreen_order_of(name).reload
  expect(order.status).to eq("pending")
  expect(order.cancelled_at).to be_nil
end

# EVG-COV-3: the investor adds received_at / investor_id fields to the redemption form before submitting
When('I add hidden order fields {string} to the form') do |values|
  kv = evergreen_kv(values)
  # "investor_id=B LLP" names the investor; the form needs its id
  if kv[:investor_id]
    kv[:investor_id] = Investor.find_by!(entity_id: @fund.entity_id, investor_name: kv[:investor_id]).id.to_s
  end
  kv[:received_at] = Time.zone.parse(kv[:received_at]).strftime("%Y-%m-%dT%H:%M") if kv[:received_at]
  evgcov_add_hidden_order_fields(kv)
end

Then('the latest order should belong to {string} on folio {string} received on {string}') do |name, folio, date|
  order = DealingOrder.order(:id).last
  expect(order.investor.investor_name).to eq(name)
  expect(order.capital_commitment&.folio_id).to eq(folio)
  expect(order.received_at.in_time_zone.to_date).to eq(Date.parse(date))
end

Then('on its dealing date the order of {string} should be queued behind {string}') do |second, first|
  later = evergreen_order_of(second, "redemption").reload
  earlier = evergreen_order_of(first, "redemption").reload
  expect(later.dealing_date_id).to eq(earlier.dealing_date_id)
  expect(later.queue_position).to be > earlier.queue_position
end
