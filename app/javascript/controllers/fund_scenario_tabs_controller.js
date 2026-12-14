import { Controller } from "@hotwired/stimulus"

// Scenario Studio tabs: keeps the open tab in the URL (?tab=flows) so reloads and shared links
// return to it. The tab panes themselves are lazy turbo-frames that load the first time they show.
export default class extends Controller {
  remember(event) {
    const tab = event.target.dataset.tab
    if (!tab) return
    const url = new URL(window.location.href)
    if (tab === "scenario") url.searchParams.delete("tab")
    else url.searchParams.set("tab", tab)
    url.searchParams.delete("add")
    url.searchParams.delete("kind")
    window.history.replaceState(window.history.state, "", url)
  }
}
