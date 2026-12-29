import { Controller } from "@hotwired/stimulus"

// The open row of the Allocations page: Share follows the amount as it is typed. Display only; the server works
// out what is saved (ExpressionOfInterest#update_percentage).
export default class extends Controller {
  static targets = ["amount", "share"]
  static values = { asked: Number }

  update() {
    const amount = parseFloat(this.amountTarget.value) || 0
    const share = this.askedValue > 0 ? (100 * amount) / this.askedValue : 0
    // Two decimals at most, none when they are zeros, as io_percent
    this.shareTarget.textContent = `${parseFloat(share.toFixed(2))}%`
  }
}
