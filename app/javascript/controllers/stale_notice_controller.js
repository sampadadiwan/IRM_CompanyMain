import { Controller } from "@hotwired/stimulus"

// On a background job's toast (users/_user_alert, documents/_generated_alert). Starting a job leaves
// a page flash such as "Document generation has started in the background." - once the job's own
// toast arrives that flash is out of date, and the two stacked up read as conflicting.
// Remove it, leaving any other flash (e.g. a validation message) alone. Job-started flashes
// (WithFlashMessages#job_started_flash) are marked data-job-started; the text match covers the
// few messages still written by hand.
const STALE_NOTICE = /generation (has )?started|check back in a few|started in the background/i

export default class extends Controller {
  connect() {
    const notice = document.getElementById("notice")
    if (!notice) return
    if (notice.hasAttribute("data-job-started") || STALE_NOTICE.test(notice.textContent)) notice.remove()
  }
}
