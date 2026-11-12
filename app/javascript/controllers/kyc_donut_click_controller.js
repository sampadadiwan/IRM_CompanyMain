/**
 * Stimulus controller that listens for kyc:donut-filter events dispatched by
 * the global Highcharts click handler (charts_handler.js) and reloads the
 * KYC dashboard table Turbo Frame with the selected status + kyc_type filters.
 */
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  connect() {
    this._handler = (event) => this._filterTable(event.detail)
    document.addEventListener("kyc:donut-filter", this._handler)
  }

  disconnect() {
    document.removeEventListener("kyc:donut-filter", this._handler)
  }

  /**
   * Reloads the KYC dashboard table Turbo Frame with donut segment filters.
   * @param {Object} detail - { status: String, kycType: String }
   */
  _filterTable({ status, kycType }) {
    const frame = document.getElementById("kyc-dashboard-table")
    if (!frame) return

    const url = new URL(window.location.href)
    url.searchParams.set("status", status)
    url.searchParams.set("kyc_type", kycType)
    url.searchParams.set("tab", "kyc_dashboard")

    frame.src = url.toString()
    frame.scrollIntoView({ behavior: "smooth", block: "start" })
  }
}
