import { Controller } from "@hotwired/stimulus"

// On a background job's toast (users/_user_alert, documents/_generated_alert). Starting a job leaves
// a page flash such as "Documentation generation started, please check back in a few mins." - once
// the job's own toast arrives that flash is out of date, and the two stacked up read as conflicting.
// Remove it, leaving any other flash (e.g. a validation message) alone.
const STALE_NOTICE = /generation started|check back in a few/i

export default class extends Controller {
  connect() {
    const notice = document.getElementById("notice")
    if (notice && STALE_NOTICE.test(notice.textContent)) notice.remove()
  }
}
