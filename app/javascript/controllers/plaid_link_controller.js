// plaid-bank-feed D2 (H1, H3, E5, E6) — opens Plaid Link for a fund's bank feed (connect) or a broken one (reconnect,
// Link's update mode). Asks CapHive for a Link token, loads Plaid's script from its CDN only when the button is clicked,
// and posts Link's public token (or the cancel) to PlaidConnectionsController#create as a normal form, so the page
// reloads with the flash. Simulated bank feeds never come here: they use CapHive's simulated Link page.
import { Controller } from "@hotwired/stimulus"

const PLAID_SCRIPT = "https://cdn.plaid.com/link/v2/stable/link-initialize.js"

export default class extends Controller {
  static values = { tokenUrl: String, createUrl: String }

  async open(event) {
    event.preventDefault()
    this.element.disabled = true
    try {
      // 1. A Link token for this fund (or for the connection being repaired)
      const response = await fetch(this.tokenUrlValue, {
        method: "POST",
        headers: { "X-CSRF-Token": this.csrfToken, "Accept": "application/json" },
        credentials: "same-origin"
      })
      const body = await response.json()
      if (!response.ok || !body.link_token) throw new Error(body.error || "Plaid couldn't start. Try again.")

      // 2. Plaid's script, once per page
      await this.loadScript()

      // 3. Link: success posts the public token and chosen accounts; exit (closed by the user) posts a cancel
      const handler = window.Plaid.create({
        token: body.link_token,
        onSuccess: (publicToken, metadata) => {
          const accountIds = (metadata.accounts || []).map((account) => account.id)
          this.submit({ public_token: publicToken, institution_name: metadata.institution?.name || "" }, accountIds)
        },
        onExit: (error) => {
          if (error) console.warn("Plaid Link exited", error.error_code)
          this.submit({ cancelled: "1" }, [])
        }
      })
      handler.open()
    } catch (error) {
      this.element.disabled = false
      window.alert(error.message)
    }
  }

  loadScript() {
    if (window.Plaid) return Promise.resolve()
    return new Promise((resolve, reject) => {
      const script = document.createElement("script")
      script.src = PLAID_SCRIPT
      script.onload = resolve
      script.onerror = () => reject(new Error("Plaid's window couldn't load. Check your connection and try again."))
      document.head.appendChild(script)
    })
  }

  // A plain form post (not fetch) so the redirect and its flash land as a normal page load
  submit(fields, accountIds) {
    const form = document.createElement("form")
    form.method = "post"
    form.action = this.createUrlValue
    form.dataset.turbo = "false"
    const add = (name, value) => {
      const input = document.createElement("input")
      input.type = "hidden"
      input.name = name
      input.value = value
      form.appendChild(input)
    }
    add("authenticity_token", this.csrfToken)
    Object.entries(fields).forEach(([name, value]) => add(name, value))
    accountIds.forEach((id) => add("account_ids[]", id))
    document.body.appendChild(form)
    form.submit()
  }

  get csrfToken() {
    return document.querySelector('meta[name="csrf-token"]')?.content
  }
}
