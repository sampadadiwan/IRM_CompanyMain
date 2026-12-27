import { Controller } from "@hotwired/stimulus"
import { watchPlan, announcePlan } from "custom/jarvis_plan_watch"

const ASK_EVERY_MS = 3000

// A plan's card. The buttons are ordinary Turbo forms; this keeps a running card moving and tells an open Jarvis panel how the plan ended.
export default class extends Controller {
  static values = { id: Number, status: String, url: String, mark: String, outcome: String }

  connect() {
    if (this.statusValue === "running") {
      this.watch()
      this.timer = setInterval(() => this.ask(), ASK_EVERY_MS)
    } else if (["done", "stopped"].includes(this.statusValue)) {
      announcePlan(this.idValue, this.outcomeValue)
    }
  }

  disconnect() { clearInterval(this.timer) }

  watch() { watchPlan(this.idValue) }

  // The runner sends each change over the socket; asking as well covers a lost socket, and a quick plan that ended before its "running" card arrived
  async ask() {
    try {
      const response = await fetch(this.urlValue, { headers: { Accept: "text/vnd.turbo-stream.html" }, credentials: "same-origin" })
      if (!response.ok) return
      const html = await response.text()
      // Redrawn only when it moved, so nothing flickers under the person's pointer
      if (this.element.isConnected && !html.includes(`data-jarvis-plan-mark-value="${this.markValue}"`)) window.Turbo.renderStreamMessage(html)
    } catch { /* offline for a moment: the next turn asks again */ }
  }
}
