import { Controller } from "@hotwired/stimulus"

// Doc-first KYC upload (investor_kycs/_doc_first_upload.html.erb): "Fill Form Manually" opens the regular new KYC
// form. Its link only repeats the page's URL, which has no investor when the KYC was started from the KYC list -
// so the stakeholder picked in the page's select was lost. On click, add that pick to the link's URL.
export default class extends Controller {
  static targets = ["investor", "link"]

  fillManually(event) {
    // No select (the investor came in the URL) or nothing picked: the link's URL is already right
    if (!this.hasInvestorTarget || !this.investorTarget.value) return

    event.preventDefault()
    // Step 1: the link's URL with the picked stakeholder, under the same key the New KYC links use
    const url = new URL(this.linkTarget.href, window.location.origin)
    url.searchParams.set("investor_kyc[investor_id]", this.investorTarget.value)
    // Step 2: open it with Turbo, as the link itself would have. Not a full page load: on a Turbo page the browser
    // Back button gets the leave guard's own popup (custom/leave_guard.js) instead of the browser's "Leave site?"
    window.Turbo ? window.Turbo.visit(url.toString()) : (window.location.href = url.toString())
  }
}
