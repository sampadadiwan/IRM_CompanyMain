// ── Submit feedback: a clicked Save shows it is working ──────────────────────────────────────────────
// Clicking Save on a form gave no sign anything was happening: the app has no rails-ujs, so the
// data-disable-with Rails puts on every `form.submit` button did nothing, and forms with Turbo off
// (data-turbo="false", about a fifth of them) got neither a disabled button nor the loading tile.
//
//   Turbo form          click ──► turbo:submit-start: spinner in the clicked button ──► turbo:submit-end: put back
//                       (Turbo itself disables the button and shows the loading tile)
//   Turbo-off form      click ──► submit, not cancelled: spinner, every submit button disabled, loading tile
//                       ──► the browser loads the next page (Back from it: pageshow puts the buttons back)
//
// A form that answers with a file instead of a page never leaves the page, so its buttons would spin on:
// mark it (or the button) data-submit-feedback="off". Forms using the submit-once controller already
// show their own spinner and are left to it.
import { Turbo } from "@hotwired/turbo-rails"

const OFF = "off"
const SPINNER_ATTR = "data-submit-feedback-spinner"
// A Turbo-off form still on the page this long after its submit answered with a file or died
// (servers give up on a request well before this), so its buttons are given back
const NATIVE_RESTORE_AFTER_MS = 60_000

// What each busy button looked like before, so it can be put back exactly (weak: a button that leaves the
// page without being put back is not kept alive by it)
const saved = new WeakMap()

// A <button> or <input type=submit> - not an <input type=image>, which has no label or text colour to work with
function isSubmitButton(el) {
  return el.type === "submit" && (el.tagName === "BUTTON" || el.tagName === "INPUT")
}

function skipped(form, submitter) {
  if (form.dataset.submitFeedback === OFF || submitter?.dataset.submitFeedback === OFF) return true
  // The KYC forms' own one-request-per-click controller does the same job
  if (form.matches('[data-controller~="submit-once"]')) return true
  return false
}

// A submit into another tab or window leaves this page where it is (getAttribute: a field named
// "target" would shadow form.target)
function opensElsewhere(form, submitter) {
  const target = submitter?.getAttribute("formtarget") || form.getAttribute("target")
  return Boolean(target) && target !== "_self"
}

// The theme's spinner for an <input type=submit>, which can hold no markup: the same ring as
// Bootstrap's .spinner-border, drawn in the button's own text colour
function spinnerImage(color) {
  const svg =
    "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 16 16'>" +
    "<style>@keyframes r{to{transform:rotate(360deg)}}g{transform-origin:8px 8px;animation:r .75s linear infinite}" +
    "@media(prefers-reduced-motion:reduce){g{animation:none}}</style>" +
    `<g><circle cx='8' cy='8' r='6.5' fill='none' stroke='${color}' stroke-width='2' stroke-dasharray='30.6 10.2'/></g></svg>`
  return `url("data:image/svg+xml,${encodeURIComponent(svg)}")`
}

// Spinner (and the button's data-disable-with text, e.g. "Extracting data from documents…") on the
// clicked button. `disable` is for Turbo-off forms; Turbo disables its submitter itself.
function markBusy(button, { disable, useDisableWith }) {
  if (saved.has(button)) return
  saved.set(button, {
    disabled: button.disabled,
    html: button.tagName === "BUTTON" ? button.innerHTML : null,
    value: button.tagName === "INPUT" ? button.value : null
  })

  const busyText = useDisableWith ? button.dataset.disableWith : null
  if (button.tagName === "BUTTON") {
    // Swap in the busy text only when it says something new (Rails' automatic one repeats the label)
    if (busyText && busyText.trim() !== button.textContent.trim()) button.textContent = busyText
    button.insertAdjacentHTML("afterbegin",
      `<span class="spinner-border spinner-border-sm me-1" role="status" aria-hidden="true" ${SPINNER_ATTR}></span>`)
  } else if (button.tagName === "INPUT") {
    if (busyText) button.value = busyText
    // Colour read before any disabling, so the ring matches the label
    button.style.backgroundImage = spinnerImage(getComputedStyle(button).color)
    button.classList.add("is-submitting")
  }
  button.setAttribute("aria-busy", "true")
  if (disable) button.disabled = true
}

// Put a button back as it was; `restoreDisabled` is false for Turbo submits, whose enabling Turbo owns
function markIdle(button, { restoreDisabled }) {
  const before = saved.get(button)
  if (!before) return
  saved.delete(button)

  if (button.tagName === "BUTTON") {
    // Turbo may already have put a data-turbo-submits-with label back; dropping our spinner is enough then
    const spinner = button.querySelector(`[${SPINNER_ATTR}]`)
    if (spinner) {
      button.innerHTML = before.html
    }
  } else if (button.tagName === "INPUT") {
    // null for a button that was only disabled (not the clicked one): its label never changed
    if (before.value !== null) button.value = before.value
    button.style.backgroundImage = ""
    button.classList.remove("is-submitting")
  }
  button.removeAttribute("aria-busy")
  if (restoreDisabled) button.disabled = before.disabled
}

// ── Turbo forms (whole-page, and inside frames / popups) ──
document.addEventListener("turbo:submit-start", (event) => {
  const { formElement: form, submitter } = event.detail.formSubmission
  // No clicked button (a form submitted from code, e.g. a filter on change): nothing to mark
  if (!submitter || !isSubmitButton(submitter) || skipped(form, submitter)) return
  // A data-turbo-submits-with label is Turbo's to show; otherwise honour data-disable-with
  markBusy(submitter, { disable: false, useDisableWith: !submitter.hasAttribute("data-turbo-submits-with") })
})

// Done - a popup or frame form that stays on screen (e.g. one re-rendered with errors) is usable again
document.addEventListener("turbo:submit-end", (event) => {
  const { submitter } = event.detail.formSubmission
  if (submitter) markIdle(submitter, { restoreDisabled: false })
})

// ── Turbo-off forms: the browser submits and loads the next page itself ──
let nativeBusy = null

function adapter() {
  return Turbo.navigator?.delegate?.adapter
}

function restoreNative() {
  if (!nativeBusy) return
  clearTimeout(nativeBusy.timer)
  nativeBusy.buttons.forEach((button) => markIdle(button, { restoreDisabled: true }))
  adapter()?.formSubmissionFinished?.()
  nativeBusy = null
}

document.addEventListener("submit", (event) => {
  const form = event.target
  if (!(form instanceof HTMLFormElement)) return
  const submitter = event.submitter
  // Wait until every listener has had its say: Turbo cancels the browser submit of forms it handles
  // (above), and client-side validation or a form's own script cancels one that must not go
  setTimeout(() => {
    if (event.defaultPrevented) return
    if (skipped(form, submitter) || opensElsewhere(form, submitter)) return
    if ((submitter?.getAttribute("formmethod") || form.getAttribute("method") || "").toLowerCase() === "dialog") return

    restoreNative()
    // Every submit button of the form, including ones outside it that point at it with form="…".
    // Disabled only now, a tick after the submit, so the clicked button's name/value was already sent.
    const buttons = Array.from(form.elements).filter(isSubmitButton)
    buttons.forEach((button) => {
      if (button === submitter) markBusy(button, { disable: true, useDisableWith: true })
      else if (!button.disabled) {
        saved.set(button, { disabled: false, html: null, value: null })
        button.disabled = true
      }
    })
    // The same loading tile Turbo shows for its own submits (custom/content_loading.scss)
    adapter()?.formSubmissionStarted?.()
    nativeBusy = { buttons, timer: setTimeout(restoreNative, NATIVE_RESTORE_AFTER_MS) }
  }, 0)
})

// Back to this page from the browser's back/forward cache: it was kept mid-submit, so put it back
window.addEventListener("pageshow", (event) => {
  if (event.persisted) restoreNative()
})
