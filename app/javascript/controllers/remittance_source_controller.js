// plaid-bank-feed ⑦ (H10, H12, E39) — the Run Remittance Reconciliation modal's source choice: "Use the bank feed"
// hides and disables the statement upload (a disabled input is neither required nor sent); "Upload a statement"
// shows it and makes it required again.
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["choice", "upload", "file"]

  connect() {
    this.toggle()
  }

  toggle() {
    const chosen = this.choiceTargets.find((radio) => radio.checked)
    const upload = !chosen || chosen.value !== "bank_feed"
    this.uploadTarget.classList.toggle("d-none", !upload)
    this.fileTarget.disabled = !upload
    this.fileTarget.required = upload
  }
}
