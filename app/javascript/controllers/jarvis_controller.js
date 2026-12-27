import { Controller } from "@hotwired/stimulus"
import { Chart } from "chart.js"

// Jarvis voice panel on the dashboard (add-jarvis-voice-spike, design card ① Panel; business-rules § 6).
//
// Owns the panel's states, hold-to-talk, the captions, the relay of Gemini's tool calls to Rails, the answer table swap, the
// turn reports and the one reconnect. It knows nothing about Gemini's wire format (custom/gemini_live_client.js) or about audio
// signal handling (custom/jarvis_audio.js, public/jarvis/pcm_worklet.js).
//
// Untrusted text (what the user said, what Jarvis said) goes into the page with textContent only. The one piece of HTML ever
// inserted is `screen_html` from POST tool_calls, which the server rendered with every value escaped.

// D66: a label that starts with one of these is also revealed when the month is said alone
const MONTHS = /^(jan|feb|mar|apr|may|jun|jul|aug|sep|sept|oct|nov|dec)[a-z]*$/i
const SESSION_ENDED = "Jarvis session ended — click Start Jarvis to continue."
const LOST = "Jarvis lost the connection — reconnecting…"
const OFF = "Jarvis is off"
const COULD_NOT_CONNECT = "Jarvis couldn't connect — try again"
const NO_ANSWER = "Jarvis didn't answer — hold Space and ask again."
const HISTORY_KEPT = 3
// phase 5 (D73, R33) — a full page load ends the sitting in this tab but not on the server; for this long the next page offers Resume Jarvis
const RESUME_KEY = "jarvis:resume"
const RESUME_MS = 120000
const RING_MS = 4000
// D23, E177 — a typed question is at most this long. The text box has no maxlength: a box that silently stops accepting letters hides why; the panel says so instead
// add-jarvis-slow-brain D49 — 2,000 everywhere, the Support Assistant's limit and words (SupportAssistantLimits::TOO_LONG)
const QUESTION_MAX = 2000
const QUESTION_TOO_LONG = "Question is too long (2,000 characters at most)"
// How long the panel waits, after the user lets go or a lookup returns, for Gemini to say anything before giving up
// A turn is reported this long after Gemini says the model turn is complete, so an answer that carries on after an early
// turnComplete (owner's real sitting: "…414.9 crore rupees, with a" became a turn of its own) is still one turn.
const QUIET_MS = 1500

// Gemini now and then writes its answer a second time as layout code after the words: "…43.65 percent.<LMDX>### Rule of 40 <Table cols=…"
// (Dec 21, 2026). The code is dropped, also while it is still arriving; words after it are kept
// What is dropped is only ever the code itself. A call or a tag that Gemini never closed used to take the words after it along: "which fund is
// doing better" lost its first sentence and began " multiple and a 17.1 percent XIRR" (Dec 21, 2026). While a piece is still arriving at the end
// of the text it is held back too, but no more than CODE_MAX letters of it: past that they are words
const CODE_MAX = 300
const TAG = new RegExp(`</?[A-Za-z][^<>]{0,${CODE_MAX}}(>|$)`, "g")
// show_table(call_ref="fc_141…", columns=["fund", "moic"]), closed or not
const CALL = new RegExp(`\\bshow_(table|chart|kpis)\\((\\s*\\w+\\s*[=:]\\s*("[^"]*"|'[^']*'|\\[[^\\]]*\\]|[\\w.-]+)\\s*,?)*(\\s*\\)|\\s*\\w*\\s*[=:]?\\s*(["'[][^\\]]{0,${CODE_MAX}})?$)?`, "g")
function withoutMarkup(text) {
  return text.replace(/<LMDX>[\s\S]*?(<\/LMDX>|$)/g, " ").replace(TAG, " ").replace(CALL, " ").replace(/ {2,}/g, " ")
}
const ANSWER_WAIT_MS = 30000
// Silence after the lookups came back. The slowest of 215 recorded answers began 3.5 seconds after them; "and against budget?" got its table and
// then nothing at all (spoken test, Dec 21, 2026). So after this long Jarvis is asked once to say the answer
const NUDGE_MS = 8000
const NUDGE = "App note, not from the user: your lookups came back and you have said nothing. Answer the user's last question now, in words, from what they returned. Do not look the same thing up again."

// state -> [label, badge classes (existing theme badge classes)]
const STATES = {
  off: [null, null],
  connecting: ["Connecting…", "bg-secondary-subtle text-secondary"],
  listening: ["Listening", "bg-success-subtle text-success"],
  hearing: ["Hearing", "bg-primary-subtle text-primary"],
  thinking: ["Thinking…", "bg-warning-subtle text-warning"],
  lookup: ["Looking up…", "bg-warning-subtle text-warning"],
  speaking: ["Speaking", "bg-info-subtle text-info"]
}

// H9/E25: Alt+J is a shortcut, not typing: it is ignored while focus is in a text field or editable area
function isTextEntry(element) {
  return !!element && !!element.closest("input:not([type='checkbox']):not([type='radio']):not([type='button']):not([type='submit']), textarea, select, [contenteditable]:not([contenteditable='false'])")
}

// H7/E14: Space talks only when focus is not somewhere Space already means something. A link is not one of them: Space on a link
// only scrolls the page, so with Jarvis on it talks (owner, 2026-12-19: "the page scrolls instead of the Talk now btn being pressed")
function spaceIsForTyping(element) {
  if (!element || element === document.body || element === document.documentElement) return false
  return !!element.closest("input, textarea, select, button, summary, [contenteditable], [role='button']")
}

// CFO review B5 — Gemini's transcript parts arrive without the space between sentences ("...about a minute.That lookup cannot..."). A part
// that starts a new sentence straight after sentence-ending punctuation gets the space; a digit is left alone so "3." + "5" is not cut.
// CFO review B1 — people let go of the talk key while the last word is still leaving their mouth. The microphone stays open this long
// after release, then activityEnd goes (the fake client in tests reads it from window.__jarvisTailMs).
export const RELEASE_TAIL_MS = 400

export function joinSpoken(previous, next) {
  if (previous && /[.!?]["')\]]?$/.test(previous) && /^[\p{L}"'(]/u.test(next)) return `${previous} ${next}`
  return previous + next
}

// Tools that draw or act on the screen, not lookups: they do not replace the lookup a held-back table came from
const DRAW_CALLS = ["show_table", "show_chart", "show_kpis"]
// Words enough to be an answer, not "Let me pull that up"
const ANSWER_LENGTH = 120
const ALREADY_SAID = ". You have already given this answer aloud: do not repeat or sum up any of it. If it was drawn, say only \"It's on screen.\""
const SCREEN_CALLS = ["show_table", "show_chart", "show_kpis", "build_deck", "explain_last_answer", "navigate_to", "highlight", "current_page"]

export default class extends Controller {
  static targets = ["start", "end", "talk", "state", "message", "empty", "live", "heard", "heardLabel", "spoken", "answer", "history", "tiles", "chart", "outbox", "pageRef", "pageScope",
                    "question", "questionError", "speak", "deep", "dig", "wait", "briefing", "ready", "readyButton", "resume", "pageRefText", "typing", "fresh", "howTo", "howToButton"]
  static values = { sessionsUrl: String, pagePath: String, pageLabel: String, pageType: String, pageId: String,
                    floating: Boolean, typed: Boolean, typedOnly: Boolean, surface: { type: String, default: "inline" }, client: { type: String, default: "gemini" } }

  connect() {
    // Links Jarvis shows open in a new tab, so the sitting here keeps going (owner, Dec 19, 2026). Added on every connect and removed on
    // every disconnect: the floating panel's element survives Turbo visits and must not collect a second listener.
    this.boundLinkClicked = this.boundLinkClicked || this.linkClicked.bind(this)
    this.element.addEventListener("click", this.boundLinkClicked)
    // phase 5 (D73, R32): Turbo moved this same element into the next page, so disconnect() just ran. The session is still ours: cancel the
    // deferred teardown and carry on (socket, microphone and audio were never touched).
    if (this.teardownTimer) {
      clearTimeout(this.teardownTimer)
      this.teardownTimer = null
      this.bindPageEvents()
      document.addEventListener("keydown", this.shortcut)
      window.addEventListener("outbox:outcome", this.outboxOutcome)
      if (this.hasDeepTarget) this.deepObserver.observe(this.deepTarget, { childList: true, subtree: true })
      this.render()
      return
    }
    this.state = "off"
    this.session = null
    this.holding = false
    this.turn = null
    this.turnSeq = 0
    // D23 — "Speak answers": off skips playback only (Gemini still produces audio; the modality is locked in the token); per sitting
    this.speakAnswers = true
    this.keyDown = this.keyDown.bind(this)
    this.keyUp = this.keyUp.bind(this)
    this.shortcut = this.shortcut.bind(this)
    // Alt+J works from the moment the page is up, whether or not a session is running
    document.addEventListener("keydown", this.shortcut)
    // Phase 6 (D39): an approval confirmed in the popup tells an open session what happened
    this.outboxOutcome = this.outboxOutcome.bind(this)
    window.addEventListener("outbox:outcome", this.outboxOutcome)
    // add-jarvis-slow-brain ⑧: a deep answer card that lands in the deep slot (route response or Turbo stream) is noticed here, once per run
    this.deepSeen = new Set()
    this.deepObserver = new MutationObserver(() => this.deepChanged())
    if (this.hasDeepTarget) this.deepObserver.observe(this.deepTarget, { childList: true, subtree: true })
    this.bindPageEvents()
    this.render()
    this.offerResume()
    // add-jarvis-wow card ③: the dashboard panel is always showing, so its briefing card is fetched now; the floating one when it opens
    if (!this.floatingValue) this.loadBriefing()
  }

  disconnect() {
    this.element.removeEventListener("click", this.boundLinkClicked)
    document.removeEventListener("keydown", this.shortcut)
    this.unbindPageEvents()
    window.removeEventListener("outbox:outcome", this.outboxOutcome)
    if (this.deepObserver) this.deepObserver.disconnect()
    if (!this.session) return this.stopPlay()
    // Leaving the page ends the session: no microphone or socket is left behind. A floating panel is data-turbo-permanent, so a Turbo
    // visit disconnects and reconnects the SAME element in one task: the teardown waits one macrotask and connect() cancels it (D73).
    this.teardownTimer = setTimeout(() => {
      this.teardownTimer = null
      if (this.session) {
        this.stopPlay()
        this.teardown({ tellServer: true })
      }
    }, 0)
  }

  // ── Alt+J ────────────────────────────────────────────────────────────────────────────────────────────────────────

  // Alt+J (by physical key, so any keyboard layout) opens the panel and starts Jarvis; Alt+J again ends it. Esc also ends it.
  // The keydown is a user gesture, so the microphone and audio are allowed to start from here.
  shortcut(event) {
    if (event.defaultPrevented) return
    if (event.code === "KeyJ" && event.altKey && !event.ctrlKey && !event.metaKey && !event.shiftKey) {
      if (isTextEntry(document.activeElement)) return
      event.preventDefault()
      return this.toggle()
    }
    // Escape does nothing to Jarvis (owner, Dec 19, 2026: "Escape should not close the jarvis window"). Esc is pressed all the time to
    // close a modal, a dropdown or a date picker on the page, and it ended the sitting with it. Alt+J and the panel's own close button
    // end Jarvis.
  }

  // Launcher click and Alt+J: off opens and starts, anything else ends
  toggle() {
    if (this.state === "off") {
      this.open()
      this.start()
    } else {
      this.end()
    }
  }

  // Off the dashboard the panel is hidden until opened, at the top of the page's content; the dashboard card is always showing
  open() {
    if (!this.floatingValue) return
    const wasOpen = this.element.classList.contains("is-open")
    this.element.classList.add("is-open")
    this.loadBriefing()
    // Alt+J pressed further down the page must not look as if it did nothing. Only when it opens: a message must not move the page
    if (!wasOpen && this.element.getBoundingClientRect().top < 0) this.element.scrollIntoView({ block: "start", behavior: "smooth" })
  }

  // ── Briefing card (add-jarvis-wow card ③ ④, D63) ──────────────────────────────────────────────────────────────────

  // GET the card as the server rendered it (204 = nothing new, no card). Silent: no session starts and nothing is played.
  async loadBriefing() {
    if (!this.hasBriefingTarget || this.briefingLoading) return
    this.briefingLoading = true
    try {
      const response = await fetch(this.briefingTarget.dataset.url, { credentials: "same-origin", headers: { Accept: "text/html" } })
      if (response.status === 200) this.fill(this.briefingTarget, await response.text())
      else this.briefingTarget.replaceChildren()
    } catch (error) {
      this.briefingTarget.replaceChildren()
    } finally {
      this.briefingLoading = false
    }
  }

  // Dismiss: tell the server how far this card went (it checks the time), then remove the card. Nothing is spoken.
  async dismissBriefing() {
    const card = this.briefingTarget.querySelector("[data-jarvis-briefing]")
    if (!card) return
    const response = await this.post(this.briefingTarget.dataset.dismissUrl, { through: card.dataset.through, session_id: this.session ? this.session.id : null })
    if (response.ok) this.briefingTarget.replaceChildren()
  }

  // Brief me: the click is the gesture that may start the session; then the same text turn as a typed "brief me". The server marks
  // it heard when read_briefing runs, so the card goes now.
  async briefMe() {
    this.briefingTarget.replaceChildren()
    this.open()
    if (this.state === "off") await this.start()
    if (this.state === "off" || !this.hasQuestionTarget) return
    this.questionTarget.value = "Brief me"
    this.sendTyped()
  }

  // "How to use": the guide is fetched on the first open (the examples name the user's own records) and kept after that
  async toggleHowTo() {
    if (!this.howToTarget.classList.contains("d-none")) return this.showHowTo(false)
    if (!this.howToTarget.childElementCount) {
      try {
        const response = await fetch(this.howToButtonTarget.dataset.jarvisUrl, { credentials: "same-origin", headers: { Accept: "text/html" } })
        if (!response.ok) throw new Error(response.status)
        this.fill(this.howToTarget, await response.text())
      } catch (error) {
        return this.showMessage("The guide could not be loaded.")
      }
    }
    this.showHowTo(true)
  }

  showHowTo(shown) {
    if (!this.hasHowToTarget) return
    this.howToTarget.classList.toggle("d-none", !shown)
    this.howToButtonTarget.setAttribute("aria-expanded", shown)
  }

  // An "Ask next" chip on the brief card: the same as Brief me, with the chip's own question typed and sent (starts the session if off)
  async askNext(event) {
    const question = event.currentTarget.dataset.question
    if (!question) return
    this.showHowTo(false)
    if (this.state === "off") await this.start()
    if (this.state === "off" || !this.hasQuestionTarget) return
    this.questionTarget.value = question
    this.sendTyped()
  }

  // The × off the dashboard (owner, Dec 19, 2026: "Jarvis needs a close btn on the top right"): the same as Alt+J. A running sitting is
  // ended (microphone, socket and Gemini stop; the turns stay in My activity), so nothing keeps listening behind a closed window.
  closeWindow() {
    if (this.state === "off") return this.close()
    this.end()
  }

  close() {
    if (!this.floatingValue) return
    this.element.classList.remove("is-open")
  }

  // ── Start / end ───────────────────────────────────────────────────────────────────────────────────────────────────

  async start() {
    if (this.state !== "off") return
    // add-jarvis-slow-brain D48 — voice switched off: no microphone, no Gemini; a session that only routes and shows cards
    if (this.typedOnlyValue) return this.startTyped()
    this.showMessage("")
    this.setState("connecting")
    // Space is Jarvis's from the click on: while it connects (microphone, session, voice link: a second or two) a press is held over
    // instead of scrolling the page, and starts the turn once the link is up (owner, 2026-12-19). Adding the same listener again later is a no-op.
    this.heldDuringConnect = false
    document.addEventListener("keydown", this.keyDown)
    document.addEventListener("keyup", this.keyUp)
    // Must happen inside the click: browsers allow audio and ask for the microphone only after a gesture
    try {
      if (this.clientValue === "fake") {
        // The test environment has no microphone or speaker: a stand-in that only counts the chunks it was asked to play (E176)
        const { FakeAudio } = await import("jarvis_test/fake_live_client")
        this.audio = new FakeAudio()
      } else {
        const { JarvisAudio } = await import("custom/jarvis_audio")
        this.audio = await JarvisAudio.open()
      }
    } catch (error) {
      this.teardown({ tellServer: false })
      return this.showMessage("Jarvis needs the microphone — allow it for this site and try again.")
    }

    const startedOn = this.pagePathValue
    const response = await this.post(this.sessionsUrlValue, { ...this.pageParams(), surface: this.surfaceValue })
    if (!response.ok) {
      this.teardown({ tellServer: false })
      return this.showMessage((response.json && response.json.error) || COULD_NOT_CONNECT)
    }
    this.session = response.json
    this.newSittingScreen(this.session.chip)
    this.turnSeq = 0
    this.turn = null
    this.speakAnswers = true
    if (this.hasSpeakTarget) this.speakTarget.checked = true
    this.showPageScope(this.session.page_scope)
    try {
      await this.openClient(this.session.token)
    } catch (error) {
      this.teardown({ tellServer: true })
      return this.showMessage(COULD_NOT_CONNECT)
    }
    // E3 — the session lasts 15 minutes; when it is up the panel says so instead of failing on the next question
    const left = new Date(this.session.expires_at).getTime() - Date.now()
    if (left > 0) this.expiryTimer = setTimeout(() => this.sessionEnded(), left)
    document.addEventListener("keydown", this.keyDown)
    document.addEventListener("keyup", this.keyUp)
    this.clearCaptions()
    this.setState("listening")
    this.focusQuestion()
    this.catchUpWithPage(startedOn)
    // Space went down while connecting and is still held: that press starts the first turn now
    if (this.heldDuringConnect) {
      this.heldDuringConnect = false
      this.press()
    }
    // add-jarvis-wow card ⑧: on stage, Start is the gesture that lets the briefing be read at once
    if (this.surfaceValue === "stage") this.briefOnStart()
  }

  // D48 — a typed-only session: the server opens it without a token; every question goes to the router (quick-profile run for A / B)
  async startTyped() {
    this.showMessage("")
    this.setState("connecting")
    const startedOn = this.pagePathValue
    const response = await this.post(this.sessionsUrlValue, this.pageParams())
    if (!response.ok) {
      this.teardown({ tellServer: false })
      return this.showMessage((response.json && response.json.error) || COULD_NOT_CONNECT)
    }
    this.session = response.json
    this.newSittingScreen(this.session.chip)
    this.turnSeq = 0
    this.turn = null
    this.showPageScope(this.session.page_scope)
    const left = new Date(this.session.expires_at).getTime() - Date.now()
    if (left > 0) this.expiryTimer = setTimeout(() => this.sessionEnded(), left)
    this.clearCaptions()
    this.setState("listening")
    this.focusQuestion()
    this.catchUpWithPage(startedOn)
  }

  // H320 — typed mode: the cursor is in the text box as soon as the panel is up (Space then types, it does not talk)
  focusQuestion() {
    if (this.typedValue && this.hasQuestionTarget) this.questionTarget.focus()
  }

  // The page the panel is on, sent as the Support Assistant window sends it. The server re-checks all of it as the user
  pageParams() {
    const params = { page_path: this.pagePathValue, page_label: this.pageLabelValue, surface: this.surfaceValue }
    if (this.pageTypeValue && this.pageIdValue) Object.assign(params, { page_type: this.pageTypeValue, page_id: this.pageIdValue })
    return params
  }

  async end() {
    this.teardown({ tellServer: true })
  }

  async openClient(token, resumeHandle) {
    const client = await this.buildClient()
    this.client = client
    await client.connect({
      token,
      model: this.session.model,
      systemInstruction: this.session.system_instruction,
      tools: this.session.tools,
      resumeHandle
    })
  }

  async buildClient() {
    const handlers = {
      onHeard: text => this.heard(text),
      onSpoken: text => this.spoken(text),
      onAudio: pcm => this.audioIn(pcm),
      onToolCall: calls => this.toolCalls(calls),
      onInterrupted: () => this.interrupted(),
      onTurnComplete: () => this.turnComplete(),
      onGoAway: () => this.connectionLost(),
      onClose: () => this.connectionLost()
    }
    // The scripted client exists only in the test environment: the server renders "fake" only there, and the importmap pins
    // the module only there
    if (this.clientValue === "fake") {
      const { FakeLiveClient } = await import("jarvis_test/fake_live_client")
      return new FakeLiveClient(handlers)
    }
    const { GeminiLiveClient } = await import("custom/gemini_live_client")
    return new GeminiLiveClient(handlers)
  }

  // ── Hold to talk ─────────────────────────────────────────────────────────────────────────────────────────────────

  keyDown(event) {
    if (event.code !== "Space" || event.ctrlKey || event.metaKey || event.altKey) return
    // Holding a key repeats keydown: each repeat must be swallowed too, or the page scrolls while the user talks
    if (event.repeat) {
      if (this.holding || this.heldDuringConnect) event.preventDefault()
      return
    }
    // Jarvis's own buttons keep focus after a click; Space there still means "talk", not "press the button"
    const focused = document.activeElement
    // E179 — a text field keeps Space for typing. The panel's own question box only while it holds text: in the empty box,
    // holding Space talks (owner, 2026-12-18: "the cursor starts moving in the text area — hold Space to speak is broken")
    const emptyQuestionBox = this.hasQuestionTarget && focused === this.questionTarget && this.questionTarget.value === ""
    if (isTextEntry(focused) && !emptyQuestionBox) return
    if (!this.element.contains(focused) && spaceIsForTyping(focused)) return
    event.preventDefault()
    if (this.state === "connecting") {
      this.heldDuringConnect = true
      return
    }
    this.press()
  }

  keyUp(event) {
    // Let go before the link was up: nothing to start, and nothing to scroll either
    if (event.code === "Space" && this.heldDuringConnect) {
      event.preventDefault()
      this.heldDuringConnect = false
      return
    }
    if (event.code !== "Space" || !this.holding) return
    event.preventDefault()
    this.release()
  }

  press(event) {
    if (event && event.cancelable) event.preventDefault()
    if (!this.client || this.holding || !["listening", "speaking", "thinking", "lookup", "hearing"].includes(this.state)) return
    // B1 — pressed again inside the tail: the same turn goes on. The pending end is cancelled; capture never stopped and activityStart
    // was already sent, so nothing is started twice.
    if (this.tailTimer) {
      clearTimeout(this.tailTimer)
      this.tailTimer = null
      this.holding = true
      this.turn.releasedAt = null
      this.setState("hearing")
      return
    }
    this.holding = true
    clearTimeout(this.answerTimer)
    this.showMessage("")
    // Pressing while Jarvis talks cuts it off
    if (this.audio) this.audio.flush()
    this.beginTurn()
    this.turn.releasedAt = null
    this.turn.firstWordMs = null
    this.clearCaptions()
    this.client.activityStart()
    if (this.audio) this.audio.startCapture(chunk => this.client && this.client.sendAudio(chunk))
    this.setState("hearing")
  }

  release() {
    if (!this.holding) return
    this.holding = false
    // B1 — keep capturing for the tail, then stop and send activityEnd. The state already reads "thinking" so the key feels released.
    this.setState("thinking")
    clearTimeout(this.tailTimer)
    this.tailTimer = setTimeout(() => this.finishRelease(), window.__jarvisTailMs ?? RELEASE_TAIL_MS)
  }

  finishRelease() {
    this.tailTimer = null
    if (!this.client || this.holding) return
    if (this.audio) this.audio.stopCapture()
    this.turn.releasedAt = performance.now()
    this.client.activityEnd()
    this.awaitAnswer()
  }

  // A plain link in the panel (a record in an answer table, "Deleted records with Restore ›", the deck, a briefing line, a citation)
  // opens in a new tab and leaves the sitting running. Left alone: links that act here (the Approve card fetches its popup as a Turbo
  // stream, modal and dropdown toggles, Stimulus actions), in-page anchors, downloads, and Ctrl/Shift/middle clicks, which the browser
  // already sends elsewhere. Jarvis's own navigate_to opens a new tab the same way (openRecord).
  linkClicked(event) {
    const link = event.target.closest("a[href]")
    if (!link || !this.element.contains(link) || event.defaultPrevented) return
    if (event.button !== 0 || event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return
    const href = link.getAttribute("href")
    if (!href || /^(#|javascript:|mailto:|tel:)/i.test(href) || link.hasAttribute("download")) return
    if (link.dataset.turboStream !== undefined || link.dataset.bsToggle || link.dataset.action || link.dataset.turboMethod) return
    if (link.target === "_blank") return
    event.preventDefault()
    window.open(link.href, "_blank", "noopener")
  }

  // ── Typed questions (D23) ────────────────────────────────────────────────────────────────────────────────────────

  // Enter sends (the box is one line); a key press while an input method is composing is not Enter
  questionKey(event) {
    if (event.key !== "Enter" || event.isComposing) return
    event.preventDefault()
    this.sendTyped()
  }

  // Sends the text box as a question over the same Live socket: the same session, tools, limits and record, marked as typed
  sendTyped() {
    if ((!this.client && !this.typedOnlyValue) || !this.session || this.holding || !["listening", "speaking", "thinking", "lookup"].includes(this.state)) return
    const text = this.questionTarget.value.trim()
    if (!text) return
    // E177 — too long: said, nothing sent, the text stays so it can be shortened
    if (text.length > QUESTION_MAX) return this.showQuestionError(QUESTION_TOO_LONG)
    this.showQuestionError("")
    clearTimeout(this.answerTimer)
    this.showMessage("")
    if (this.audio) this.audio.flush()
    this.beginTurn()
    this.clearCaptions()
    this.turn.inputMode = "text"
    this.turn.heard = text
    this.turn.content = true
    this.turn.releasedAt = performance.now()
    // X131 — what was typed goes in as text, never as markup
    this.heardLabelTarget.textContent = "You typed:"
    this.heardTarget.textContent = text
    this.questionTarget.value = ""
    // Hand the cursor back to the page: the next Space talks instead of typing into the emptied box (owner, 2026-12-18)
    this.questionTarget.blur()
    if (this.typedOnlyValue) return this.askWithoutVoice(text)
    this.client.sendText(text)
    this.routeQuestion(text)
    this.setState("thinking")
    this.awaitAnswer()
  }

  // D48 — no Gemini: the route is the whole question. The server answers A / B with a quick-profile run and C with the offer; the card
  // (progress, then the answer) comes back in the response and over the Turbo stream.
  async askWithoutVoice(text) {
    this.setState("thinking")
    await this.routeQuestion(text)
    if (this.state === "thinking") this.setState("listening")
  }

  // D39, E262 — after a confirmation Jarvis is told, as text, what the server did. Only while a session is open: with none, the result stays on
  // screen only. It is the server's own sentence (X-Outbox-Outcome); the model is told never to say "sent" without it.
  outboxOutcome(event) {
    const text = event.detail && event.detail.text
    if (!text || !this.client || !this.session || !["listening", "speaking", "thinking", "lookup"].includes(this.state)) return
    this.tellModel(`${event.detail.source || "Outbox"} update: ${text}`, "App update:", text)
  }

  // A turn started by the app: the model is told `text`, the panel shows `shown` under its own label
  tellModel(text, label, shown) {
    clearTimeout(this.answerTimer)
    if (this.audio) this.audio.flush()
    this.beginTurn()
    this.clearCaptions()
    this.turn.inputMode = "text"
    this.turn.heard = text
    this.turn.content = true
    this.turn.releasedAt = performance.now()
    this.heardLabelTarget.textContent = label
    this.heardTarget.textContent = shown
    this.client.sendText(text)
    this.setState("thinking")
    this.awaitAnswer()
  }

  showQuestionError(text) {
    this.questionErrorTarget.textContent = text
    this.questionErrorTarget.classList.toggle("d-none", !text)
  }

  // The "This page" pill: shown only when the server started the session with a limit for this page's record (a record the user may
  // not see has none). A new session always starts with it on.
  showPageScope(scope) {
    if (!this.hasPageRefTarget) return
    this.pageRefTarget.classList.toggle("d-none", !scope)
    this.pageScopeTarget.checked = !scope || scope.on !== false
  }

  // The click only asks; the server decides (and holds the answer for every lookup). Gemini is told in-session so it words its answers
  // right, but nothing depends on it hearing that.
  async togglePageScope() {
    if (!this.session) return
    const wanted = this.pageScopeTarget.checked
    const response = await this.request("PATCH", `${this.sessionsUrlValue}/${this.session.id}/page_scope`, { on: wanted })
    if (!response.ok) {
      this.pageScopeTarget.checked = !wanted
      return this.showMessage((response.json && response.json.error) || COULD_NOT_CONNECT)
    }
    this.pageScopeTarget.checked = response.json.on
    if (this.client) {
      const label = response.json.label
      this.client.sendNote(response.json.on ? `[Scope] Lookups are now limited to ${label}.` : `[Scope] Lookups are no longer limited to ${label}; they may look across records.`)
    }
  }

  toggleSpeak() {
    this.speakAnswers = this.speakTarget.checked
    // Switching off while Jarvis is talking stops what is queued
    if (!this.speakAnswers && this.audio) this.audio.flush()
    if (!this.speakAnswers) this.endReveal()
  }

  // Never sit in Thinking forever: if Gemini says nothing at all, say so and go back to Listening
  awaitAnswer() {
    clearTimeout(this.answerTimer)
    this.answerTimer = setTimeout(() => {
      if (!["thinking", "lookup"].includes(this.state)) return
      if (this.turn) this.turn.waitingForAnswer = false
      this.reportTurn()
      this.showMessage(NO_ANSWER)
      this.setState("listening")
    }, ANSWER_WAIT_MS)
  }

  // Once for a question, and never when the answer was already given before the drawing was asked for
  nudgeIfSilent() {
    clearTimeout(this.nudgeTimer)
    const turn = this.turn
    if (!turn || turn.nudged || turn.spoken.length >= ANSWER_LENGTH) return
    this.nudgeTimer = setTimeout(() => {
      if (this.turn !== turn || this.holding || !this.client || !["thinking", "lookup"].includes(this.state)) return
      turn.nudged = true
      this.client.sendText(NUDGE)
      this.awaitAnswer()
    }, window.__jarvisNudgeMs ?? NUDGE_MS)
  }

  answerStarted() {
    clearTimeout(this.answerTimer)
    clearTimeout(this.nudgeTimer)
    // The answer is (still) coming: whatever "complete" Gemini sent earlier was not the end of it
    clearTimeout(this.finishTimer)
    if (this.turn) this.turn.answered = true
    this.routeSpoken()
    // t3: the first word of the answer (after the lookups, when there were any)
    if (this.turn && this.turn.toolsDoneAt != null && this.turn.answerAt == null) this.turn.answerAt = performance.now()
    if (this.turn) this.turn.waitingForAnswer = false
  }

  // ── What Gemini sends ────────────────────────────────────────────────────────────────────────────────────────────

  heard(text) {
    if (this.reading) return // the read-aloud of a deep answer is not something the user said
    this.ensureTurn()
    this.turn.heard += text
    this.turn.content = true
    this.heardTarget.textContent = this.turn.heard
  }

  spoken(text) {
    if (this.reading) return this.readSpoken(text)
    this.ensureTurn()
    this.answerStarted()
    this.turn.spokenRaw = joinSpoken(this.turn.spokenRaw || "", text)
    this.turn.spoken = withoutMarkup(this.turn.spokenRaw)
    this.turn.content = true
    this.spokenTarget.textContent = this.turn.spoken
    this.revealSpoken(text)
    // Words that follow an already reported turn with no new question (no press, no typing) are the tail of that answer, not a new
    // turn: report the turn again with the full text once it goes quiet (the server keeps the longer text)
    if (this.turn.reported) {
      this.turn.reported = false
      this.finishSoon()
    }
  }

  audioIn(pcm) {
    if (this.reading) return this.readAudio(pcm)
    this.ensureTurn()
    this.answerStarted()
    this.turn.content = true
    if (this.turn.releasedAt && this.turn.firstWordMs === null) this.turn.firstWordMs = Math.round(performance.now() - this.turn.releasedAt)
    // E176 — Speak answers off: the chunk is dropped before playback; the captions and the screen still show the answer
    if (!this.speakAnswers) return
    if (this.audio) this.audio.play(pcm)
    if (!this.holding) this.setState("speaking")
  }

  // E15 — Gemini stopped talking because the user spoke over it: drop what is queued and listen. This is not a new turn by itself:
  // a turn starts when the user presses Space or sends a typed question (beginTurn), so any words still arriving belong to this turn.
  interrupted() {
    if (this.audio) this.audio.flush()
    if (this.reading) return this.endReading()
    this.reportTurn()
    this.setState("hearing")
  }

  turnComplete() {
    if (this.reading) return this.endReading()
    // Gemini closes the model turn that made a tool call, then opens a new one for the answer once the lookup is back
    // (seen on the first real run). That first "complete" is not the end of the question: keep the turn open so the answer
    // is recorded with it, and keep showing Looking up / Thinking.
    if (this.turn && this.turn.waitingForAnswer) return
    clearTimeout(this.answerTimer)
    if (this.turn && this.turn.pendingTable && !this.turn.tableShown) this.showTable(this.turn.pendingTable)
    if (this.turn) this.turn.pendingTable = null
    // Not reported yet: Gemini sometimes says "complete" part-way through one answer and goes on talking
    this.finishSoon()
    if (!this.holding) this.setState("listening")
  }

  // Report the turn once nothing has arrived for QUIET_MS (or earlier, when the next question or the end of the sitting comes)
  finishSoon() {
    clearTimeout(this.finishTimer)
    this.finishTimer = setTimeout(() => this.reportTurn(), QUIET_MS)
  }

  async toolCalls(calls) {
    this.ensureTurn()
    this.turn.content = true
    this.routeSpoken()
    // D20 — t1: the model asked for its first lookup
    if (this.turn.firstToolAt == null) this.turn.firstToolAt = performance.now()
    this.turn.waitingForAnswer = true
    clearTimeout(this.answerTimer)
    clearTimeout(this.nudgeTimer)
    this.setState("lookup")
    const seq = this.turn.seq
    // Said before the drawing was asked for: what is already an answer must not be given again when the drawing is back
    const answered = this.turn.spoken.length >= ANSWER_LENGTH && calls.every((call) => DRAW_CALLS.includes(call.name))
    const responses = await Promise.all(calls.map(call => this.relay(call, seq)))
    if (answered) responses.forEach((response) => { if (typeof response.output === "string") response.output += ALREADY_SAID })
    if (this.client && responses.length) {
      // t2: the lookups are back and sent on to the model
      if (this.turn) this.turn.toolsDoneAt = performance.now()
      this.client.sendToolResponses(responses)
      this.awaitAnswer()
      this.nudgeIfSilent()
    }
  }

  // One tool call to Rails; Rails runs it as the signed-in user. Returns what Gemini should hear.
  async relay(call, turnSeq) {
    const response = await this.post(`${this.sessionsUrlValue}/${this.session.id}/tool_calls`, {
      call_ref: String(call.id), name: call.name, args: call.args || {}, turn_seq: turnSeq
    })
    if (response.status === 410) {
      this.sessionEnded()
      return { id: call.id, name: call.name, output: SESSION_ENDED }
    }
    if (response.status === 403) {
      this.teardown({ tellServer: false })
      this.showMessage((response.json && response.json.error) || OFF)
      return { id: call.id, name: call.name, output: "Jarvis is not available." }
    }
    if (!response.ok) return { id: call.id, name: call.name, output: "lookup failed" }
    const html = response.json.screen_html
    // A lookup's own table is held back: it is drawn at the end of the answer only if Jarvis drew no table, and only if no
    // other lookup came after it (a calls list read to find an id must not sit under an "outstanding" answer)
    if (this.turn && html && html.includes("data-jarvis-auto")) this.turn.pendingTable = html
    else if (this.turn && !SCREEN_CALLS.includes(call.name)) this.turn.pendingTable = null
    if (html && !html.includes("data-jarvis-auto")) {
      if (this.turn && response.json.slot === "table") this.turn.tableShown = true
      this.showScreen(response.json.slot, html)
    }
    // phase 5: the server's own answer to navigate_to (a path it built from a record it checked) and highlight (a key from its list)
    if (response.json.navigate) this.openRecord(response.json.navigate, response.json.navigate_label)
    if (response.json.highlight) this.ring(response.json.highlight)
    return { id: call.id, name: call.name, output: response.json.for_model }
  }

  // ── The answer: tiles, table (or comparison) and chart ───────────────────────────────────────────────────────────

  // screen_html is built by Rails from the server's own lookup rows with every value escaped (JarvisAnswerTable, JarvisPivot,
  // JarvisAnswerChart, JarvisKpiTiles). `slot` says where it goes: tiles above, table and chart side by side below.
  showScreen(slot, html) {
    if (slot === "deep") return this.showDeep(html)
    if (this.surfaceValue === "stage" && slot !== "outbox") this.stageLatestOnly()
    // a new chart replaces the last: the chart-renderer controller connects as it is inserted
    if (slot === "chart") { this.endReveal(); this.fill(this.chartTarget, html); this.bringIntoView(this.chartTarget); return this.startReveal() }
    if (slot === "tiles") return this.fill(this.tilesTarget, html)
    // The Outbox cards (drafted batch, Approve card) stay until the next Outbox card replaces them: a new question must not remove an approval the
    // person is about to use
    if (slot === "outbox") return this.hasOutboxTarget ? this.fill(this.outboxTarget, html) : null
    this.showTable(html)
  }

  fill(target, html) {
    const holder = document.createElement("div")
    holder.innerHTML = html
    target.replaceChildren(...holder.childNodes)
  }

  // A new table replaces the last one; the last three earlier ones stay below as collapsed history
  showTable(html) {
    const previous = this.answerTarget.firstElementChild
    // A table drawn automatically with a lookup is only a stand-in: what replaces it in the same answer takes its place. (A new
    // question moves it to the history itself, in clearScreen, like any other table)
    if (previous && !previous.matches("[data-jarvis-auto]")) this.addHistory(previous)
    this.fill(this.answerTarget, html)
    this.bringIntoView(this.answerTarget)
  }

  // E178 — a new question clears the tiles and the chart; the table it answered moves to the history
  clearScreen() {
    this.tilesTarget.replaceChildren()
    this.chartTarget.replaceChildren()
    const previous = this.answerTarget.firstElementChild
    // One opened again for the last answer is closed: old figures stood open under an answer about something else
    if (this.justFolded) this.justFolded.open = false
    this.justFolded = null
    if (previous) {
      this.justFolded = this.addHistory(previous)
      this.answerTarget.replaceChildren()
    }
  }

  addHistory(node) {
    const details = document.createElement("details")
    details.className = "small mb-1"
    const summary = document.createElement("summary")
    const header = node.querySelector("p")
    summary.textContent = header ? header.textContent : "Earlier answer"
    summary.className = "text-muted"
    details.append(summary, node)
    this.historyTarget.prepend(details)
    while (this.historyTarget.children.length > HISTORY_KEPT) this.historyTarget.lastElementChild.remove()
    return details
  }

  // "What's our IRR on it?" is often answered from the table just shown, without a new lookup: that table is opened again, so the figures
  // being said are on screen. So is "I don't see the table": asking for it had folded it away, and it stayed folded because the answer held
  // no figure (owner, Dec 21, 2026). An answer that drew nothing and looked nothing up always gets the last table back
  unfoldForFollowUp(turn) {
    const drawn = [this.answerTarget, this.tilesTarget, this.chartTarget].some((target) => target.childElementCount > 0)
    if (this.justFolded && !drawn && turn.firstToolAt == null) this.justFolded.open = true
  }

  // A table that lands below the edge of the window is not seen at all, and the panel sits low on the dashboard. "nearest" moves the page only as
  // far as is needed, and not at all when it is already in view
  bringIntoView(target) {
    if (!target.firstElementChild || !target.scrollIntoView) return
    const box = target.getBoundingClientRect()
    // Its top is what has to be seen: a long table may run on below
    if (box.top < 0 || box.top > window.innerHeight * 0.7) target.scrollIntoView({ block: "nearest", behavior: "smooth" })
  }

  // ── Routing and the deep dive (add-jarvis-slow-brain) ──────────────────────────────────────────────────────────────

  // The final transcript of a spoken question goes to the server once, as soon as the model starts to answer or look something up. The
  // server decides A / B / C; nothing about the type comes from here.
  routeSpoken() {
    const turn = this.turn
    if (!turn || turn.routed || !turn.heard || turn.inputMode === "text") return
    this.routeQuestion(turn.heard)
  }

  // dig: true is the Dig deeper button, which is itself the user's yes
  async routeQuestion(text, dig = false) {
    const turn = this.turn
    if (!this.session || !turn || (turn.routed && !dig)) return
    turn.routed = true
    turn.lastQuestion = text
    this.showDig(true)
    const response = await this.post(`${this.sessionsUrlValue}/${this.session.id}/routes`, { ...this.pageParams(), text, turn_seq: turn.seq, dig })
    if (!response.ok || !response.json) return this.typedOnlyValue ? this.showMessage((response.json && response.json.error) || "") : undefined
    // The card is HTML the server built from the offer or the run, with every value escaped
    if (response.json.card_html) this.showDeep(response.json.card_html)
    // Gemini is told the offer's id as a note, so a spoken yes can name it; no reply is asked for
    if (response.json.offer_id && !dig && this.client && this.client.sendNote) {
      this.noteWhenQuiet(`App note, not from the user, do not answer it: deep dive offer ${response.json.offer_id} is open. If the user agrees, call approve_deep_dive with offer_id ${response.json.offer_id}.`)
    }
  }

  // Any note cuts off the answer Gemini is giving at that moment. Sent while it was still looking things up, the offer's note left "why did
  // EBITDA go negative?" with no answer at all (spoken test, Dec 21, 2026). So it waits until the answer is over
  noteWhenQuiet(text) {
    if (this.turn && !this.turn.reported) this.waitingNote = text
    else this.client.sendNote(text)
  }

  sendWaitingNote() {
    const text = this.waitingNote
    this.waitingNote = null
    if (text && this.client && this.client.sendNote) this.client.sendNote(text)
  }

  // The Dig deeper button on an answer: the same question, now with the user's yes
  dig() {
    const text = this.turn && this.turn.lastQuestion
    if (text) this.routeQuestion(text, true)
  }

  showDig(visible) {
    if (this.hasDigTarget) this.digTarget.classList.toggle("d-none", !visible)
  }

  // A Deep dive card: the newest replaces the one in the panel; later changes arrive as Turbo streams replacing it by id
  showDeep(html) {
    if (!this.hasDeepTarget) return
    this.fill(this.deepTarget, html)
    // The card has its own Dig deeper / Cancel buttons: the general one would say the same twice
    this.showDig(false)
  }

  // Dig deeper, Not now and Cancel on the card: the server answers with the card's next state
  async deepAction(event) {
    const url = event.currentTarget.dataset.jarvisUrl
    if (!url) return
    event.currentTarget.disabled = true
    const response = await this.post(url, null)
    if (response.json && response.json.card_html) this.showDeep(response.json.card_html)
  }

  // ── Delivering a deep answer (add-jarvis-slow-brain ⑧, D45, D46) ───────────────────────────────────────────────────

  // The brief card (read_briefing, slot "deep") has no data-jarvis-run-id, so it is skipped here on purpose: it is not a deep run, there is
  // nothing to mark delivered and Jarvis has already said its short spoken version.
  // The deep slot changed: a card that arrived by itself (data-jarvis-live) counts as delivered, and Jarvis reads its Spoken text once.
  // Cards opened from Ready answers carry no data-jarvis-live: opening is the user's own act, ▶ Play is how they hear it.
  deepChanged() {
    const card = this.deepTarget.querySelector("[data-jarvis-run-id][data-jarvis-live]")
    if (!card || this.deepSeen.has(card.dataset.jarvisRunId)) return
    this.deepSeen.add(card.dataset.jarvisRunId)
    this.markDelivered(card.dataset.jarvisDeliverUrl)
    this.readCard(card)
  }

  // A live session with Speak answers on: the Live model is asked to read the checked script word for word (a read-only text turn, never
  // anything else from the run: X323). Otherwise the card is only shown.
  readCard(card) {
    const script = card.dataset.jarvisSpoken
    if (!script || !this.speakAnswers || !this.session || !this.client || !this.client.readVerbatim) return
    this.reading = { card, script, heard: "", points: Array.from(card.querySelectorAll("[data-jarvis-point]")), seen: [] }
    this.client.readVerbatim(script)
  }

  // The transcript of what Jarvis reads: shown as the caption, and each supported key point is lit as the read passes its share of the script
  readSpoken(text) {
    const reading = this.reading
    reading.heard += text
    this.spokenTarget.textContent = reading.heard
    this.light(reading.card, reading.points, reading.heard.length / reading.script.length, reading.seen)
  }

  readAudio(pcm) {
    if (this.audio && this.speakAnswers) this.audio.play(pcm)
    if (!this.holding) this.setState("speaking")
  }

  // The read is over (turn complete, interrupted, or the user speaks again): points go dark, and the card says whether what was said matched
  endReading() {
    const reading = this.reading
    if (!reading) return
    this.reading = null
    const norm = value => value.toLowerCase().replace(/[^\p{L}\p{N}]+/gu, " ").trim()
    if (reading.heard) reading.card.dataset.jarvisReadMatch = String(norm(reading.heard) === norm(reading.script))
    this.light(reading.card, reading.points, 0, reading.seen)
    if (this.state === "speaking" && !this.holding) this.setState("listening")
  }

  // Lights point n of N when `fraction` of the script has been spoken (the first point from the first word, the last when the script ends);
  // 0 puts them all out. `seen` keeps the order lit, in the card's data-jarvis-lit-seen, so the read can be checked afterwards.
  light(card, points, fraction, seen) {
    const lit = fraction > 0 && points.length ? Math.min(points.length, Math.max(1, Math.ceil(fraction * points.length - 1e-9))) : 0
    points.forEach((point, i) => point.classList.toggle("is-lit", i + 1 === lit))
    if (lit && !seen.includes(lit)) {
      seen.push(lit)
      card.dataset.jarvisLitSeen = seen.join(",")
    }
  }

  // ▶ Play: the browser's own voice reads the Spoken text, with or without a Jarvis session (E368). Points are lit as it passes them.
  play(event) {
    const card = event.currentTarget.closest("[data-jarvis-spoken]")
    const text = card && card.dataset.jarvisSpoken
    if (!text || !window.speechSynthesis) return
    this.stopPlay()
    const points = Array.from(card.querySelectorAll("[data-jarvis-point]"))
    const seen = []
    const utterance = new SpeechSynthesisUtterance(text)
    utterance.onboundary = boundary => this.light(card, points, (boundary.charIndex + 1) / text.length, seen)
    utterance.onend = () => this.light(card, points, 0, seen)
    this.playing = { card, points, seen }
    window.speechSynthesis.speak(utterance)
  }

  stopPlay() {
    if (this.playing) this.light(this.playing.card, this.playing.points, 0, this.playing.seen)
    this.playing = null
    if (window.speechSynthesis) window.speechSynthesis.cancel()
  }

  // The answer has been shown to the user: the server stamps delivered_at and the badge falls
  async markDelivered(url) {
    if (!url) return
    const response = await this.request("PATCH", url, null)
    if (response.ok && response.json) this.setReadyCount(response.json.count)
  }

  // Every "N answers ready" badge on the panel (the launcher and the Ready answers button) says the same number
  setReadyCount(count) {
    this.element.querySelectorAll(".jv-ready-count").forEach(badge => {
      badge.dataset.count = String(count)
      badge.classList.toggle("d-none", count === 0)
      badge.title = `${count} ${count === 1 ? "answer" : "answers"} ready`
      badge.firstChild.nodeValue = String(count)
      badge.lastElementChild.textContent = ` ${count === 1 ? "answer" : "answers"} ready`
    })
  }

  // The Ready answers button: the list of answers that finished while the user was away (the server renders it); again closes it
  async toggleReady() {
    if (!this.hasReadyTarget) return
    if (this.readyTarget.firstElementChild) return this.closeReady()
    const response = await this.request("GET", this.readyButtonTarget.dataset.jarvisUrl, null)
    if (!response.ok || !response.json) return
    this.fill(this.readyTarget, response.json.html)
    this.readyButtonTarget.setAttribute("aria-expanded", "true")
    this.open()
  }

  // Close on an answer opened in place takes that card away (it stays under Ready answers and in My activity); anywhere else it closes
  // the Ready answers area as before
  closeReady(event) {
    const card = event && event.currentTarget ? this.conversationCard(event.currentTarget) : null
    if (card) {
      this.stopPlay()
      return card.remove()
    }
    this.stopPlay()
    this.readyTarget.replaceChildren()
    if (this.hasReadyButtonTarget) this.readyButtonTarget.setAttribute("aria-expanded", "false")
  }

  // One answer from the list (or the "Open answer" line on the progress card): its card replaces the list, and opening it marks it delivered
  // "Open answer" on a progress card in this conversation opens the answer IN PLACE of that card, where the user clicked (owner, Dec 19,
  // 2026: it used to open at the top of the panel, away from its card and above the questions asked since). Picked from the Ready
  // answers list, it opens in the list's place as before.
  async openReady(event) {
    const { jarvisUrl, jarvisDeliveredUrl } = event.currentTarget.dataset
    const card = this.conversationCard(event.currentTarget)
    const response = await this.request("GET", jarvisUrl, null)
    if (!response.ok || !response.json) return
    if (card && card.isConnected) {
      const holder = document.createElement("div")
      holder.innerHTML = response.json.card_html
      card.replaceWith(...holder.childNodes)
    } else {
      this.fill(this.readyTarget, response.json.card_html)
    }
    this.markDelivered(jarvisDeliveredUrl)
    this.open()
  }

  // The card in this conversation's card area that holds the element, or null when the element is in the Ready answers area
  conversationCard(element) {
    if (!this.hasDeepTarget) return null
    const card = element.closest(".jv-deep")
    return card && this.deepTarget.contains(card) ? card : null
  }

  // ── Turns ────────────────────────────────────────────────────────────────────────────────────────────────────────

  ensureTurn() {
    if (!this.turn) this.beginTurn()
  }

  // A turn starts when the user starts to talk (or Gemini reports an interruption). A turn that has said or done something is
  // reported and replaced; one that is still untouched is reused, so a press followed by Gemini's own "interrupted" is one turn.
  beginTurn() {
    this.endReading() // the user is asking again: the read-aloud stops
    if (this.turn && !this.turn.content) return
    // The user is asking again before Jarvis said anything: the earlier question was cut off, not "answered with nothing"
    if (this.turn && !this.turn.spoken && !this.turn.answered) this.turn.outcome = "interrupted"
    this.reportTurn()
    this.clearScreen()
    this.turnSeq += 1
    this.turn = { seq: this.turnSeq, heard: "", spoken: "", content: false, reported: false, releasedAt: null, firstWordMs: null, inputMode: "voice", firstToolAt: null, toolsDoneAt: null, answerAt: null, answered: false, outcome: null }
  }

  reportTurn() {
    const turn = this.turn
    if (!turn || turn.reported || !turn.content || !this.session) return
    turn.reported = true
    clearTimeout(this.finishTimer)
    // Reported once the answer has been quiet for a while: only now can a note not cut it off
    this.sendWaitingNote()
    this.unfoldForFollowUp(turn)
    const now = performance.now()
    const report = this.post(`${this.sessionsUrlValue}/${this.session.id}/turns`, {
      turn_seq: turn.seq,
      heard_text: turn.heard,
      spoken_text: turn.spoken,
      first_word_ms: turn.firstWordMs,
      total_ms: turn.releasedAt ? Math.round(now - turn.releasedAt) : null,
      input_mode: turn.inputMode,
      outcome: turn.outcome,
      ...this.toolTimings(turn)
    })
    report.then((response) => { if (response && response.json && response.json.look_again) this.lookAgain(turn, response.json.look_again) })
  }

  // The server found that the answer just given was never looked up (JarvisAnswerGuard). Jarvis is sent back to look, once, unless the user has
  // moved on. It is shown as the app's own words, never as something the user said
  lookAgain(turn, text) {
    if (this.turn !== turn || this.holding || turn.firstToolAt != null || !this.client || !["listening", "speaking"].includes(this.state)) return
    this.tellModel(text, "App check:", "that answer was not looked up. Looking again.")
  }

  // D20 — the time before the first lookup (the model thinking), the lookups themselves, and the time to the first word after them.
  // Null for a turn that ran no lookup, or for a mark that never came.
  toolTimings(turn) {
    const span = (from, to) => (from != null && to != null && to >= from) ? Math.round(to - from) : null
    return {
      first_tool_ms: span(turn.releasedAt, turn.firstToolAt),
      tools_ms: span(turn.firstToolAt, turn.toolsDoneAt),
      after_tools_ms: span(turn.toolsDoneAt, turn.answerAt)
    }
  }

  // ── Connection loss: one retry, then off ─────────────────────────────────────────────────────────────────────────

  async connectionLost() {
    if (!this.session || this.reconnecting || this.ending) return
    this.reconnecting = true
    this.holding = false
    clearTimeout(this.tailTimer)
    this.tailTimer = null
    if (this.audio) { this.audio.stopCapture(); this.audio.flush() }
    this.setState("connecting")
    this.showMessage(LOST)
    const resumeHandle = this.client && this.client.resumeHandle
    const response = await this.post(`${this.sessionsUrlValue}/${this.session.id}/reconnect`, this.pageParams())
    if (response.status === 410) {
      this.reconnecting = false
      return this.sessionEnded()
    }
    try {
      if (!response.ok) throw new Error((response.json && response.json.error) || OFF)
      await this.openClient(response.json.token, resumeHandle)
    } catch (error) {
      this.reconnecting = false
      const text = response.json && response.json.error
      this.teardown({ tellServer: true })
      return this.showMessage(text ? `${OFF} — ${text}` : OFF)
    }
    this.reconnecting = false
    this.showMessage("")
    this.setState("listening")
  }

  sessionEnded() {
    this.teardown({ tellServer: false })
    this.showMessage(SESSION_ENDED)
  }

  // Everything back to Off: socket, microphone, speaker, timers, key listeners. The caller sets any message afterwards.
  teardown({ tellServer }) {
    this.ending = true
    clearTimeout(this.expiryTimer)
    clearTimeout(this.answerTimer)
    clearTimeout(this.finishTimer)
    clearTimeout(this.tailTimer)
    this.tailTimer = null
    this.endReading()
    this.endReveal()
    document.removeEventListener("keydown", this.keyDown)
    document.removeEventListener("keyup", this.keyUp)
    this.heldDuringConnect = false
    if (this.turn) this.reportTurn()
    if (tellServer && this.session) this.request("DELETE", `${this.sessionsUrlValue}/${this.session.id}`, null, { keepalive: true })
    if (this.client) this.client.close()
    if (this.audio) this.audio.close()
    this.client = null
    this.audio = null
    this.session = null
    this.turn = null
    this.holding = false
    this.reconnecting = false
    this.ending = false
    // Ending on purpose forgets a pending resume; a full page load (pageHide) keeps the one it just stored
    if (!this.keepResume) this.clearResume()
    this.setState("off")
    // A plain end closes a floating panel; a message set afterwards by the caller (microphone refused...) reopens it
    this.close()
  }

  // ── Stage (add-jarvis-wow card ⑧) ────────────────────────────────────────────────────────────────────────────────────

  // Stage shows the latest screen only, no history: the room reads one thing at a time
  stageLatestOnly() {
    this.tilesTarget.replaceChildren()
    this.answerTarget.replaceChildren()
    this.chartTarget.replaceChildren()
    this.historyTarget.replaceChildren()
  }

  // Start's click is the gesture for the first spoken words: "Brief me" goes in as the same typed turn as the card's button
  briefOnStart() {
    if (!this.hasQuestionTarget || this.state !== "listening") return
    this.questionTarget.value = "Brief me"
    this.sendTyped()
  }

  fullscreen() {
    const stage = this.element.closest(".jarvis-stage")
    if (document.fullscreenElement) document.exitFullscreen()
    else if (stage && stage.requestFullscreen) stage.requestFullscreen()
  }

  // The typed-question box is hidden on stage until asked for
  toggleTyping() {
    const stage = this.element.closest(".jarvis-stage")
    if (!stage) return
    const typing = stage.classList.toggle("is-typing")
    if (this.hasTypingTarget) this.typingTarget.setAttribute("aria-pressed", String(typing))
    if (typing && this.hasQuestionTarget) this.questionTarget.focus()
  }

  // ── Chart reveal (add-jarvis-wow D66) ──────────────────────────────────────────────────────────────────────────────

  // A chart that lands is masked after its first point, then grows as Jarvis names its labels (output transcript chunks); a timer
  // reveals one more point every 6 s / n, so it is complete by 6 s even if nothing matches. Reduced motion or Speak answers off: drawn whole.
  async startReveal() {
    const card = this.chartTarget.querySelector("[data-jarvis-reveal]")
    if (!card) return
    let labels = []
    try { labels = JSON.parse(card.dataset.jarvisReveal) } catch (error) { return }
    if (!this.speakAnswers || window.matchMedia("(prefers-reduced-motion: reduce)").matches || labels.length < 2) {
      card.dataset.jarvisRevealed = String(labels.length) // drawn whole
      return
    }
    // Set at once so words spoken while the canvas is still being built are not lost
    const reveal = { card, labels, chart: null, original: [], shown: 0, said: "" }
    this.reveal = reveal
    // the chart-renderer controller connects as the markup is inserted: wait for its canvas
    let chart = null
    for (let i = 0; i < 20 && !chart; i++) {
      await new Promise(resolve => requestAnimationFrame(resolve))
      if (this.reveal !== reveal || !card.isConnected) return
      const canvas = card.querySelector("canvas")
      chart = canvas && Chart.getChart(canvas)
    }
    if (!chart) return this.endReveal()
    reveal.chart = chart
    reveal.original = chart.data.datasets.map(set => set.data.slice())
    this.showPoints(reveal, 1)
    this.matchSaid(reveal)
    reveal.timer = setInterval(() => this.showPoints(reveal, reveal.shown + 1), 6000 / labels.length)
  }

  // Show the first `count` points (never fewer than before): the rest are null, which Chart.js does not draw
  showPoints(reveal, count) {
    if (this.reveal !== reveal || !reveal.chart || count <= reveal.shown) return
    reveal.shown = Math.min(count, reveal.labels.length)
    reveal.chart.data.datasets.forEach((set, i) => { set.data = reveal.original[i].map((value, j) => (j < reveal.shown ? value : null)) })
    reveal.chart.update(reveal.shown === 1 ? "none" : undefined)
    reveal.card.dataset.jarvisRevealed = String(reveal.shown)
    if (reveal.shown >= reveal.labels.length) this.endReveal()
  }

  revealSpoken(text) {
    if (!this.reveal) return
    this.reveal.said += ` ${text}`
    this.matchSaid(this.reveal)
  }

  // Whole words, any case: "Call 3" in "call 3 is the largest" reveals up to point 3. A label that starts with a month name ("Mar 2026")
  // also matches the month said alone.
  matchSaid(reveal) {
    if (!reveal.chart) return
    let highest = -1
    reveal.labels.forEach((label, i) => {
      const month = (label.match(/^[A-Za-z]{3,9}(?=\b)/) || [])[0]
      const names = [label, ...(month && MONTHS.test(month) && label.length > month.length ? [month] : [])]
      if (names.some(name => new RegExp(`(^|\\W)${name.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}(?=\\W|$)`, "i").test(reveal.said))) highest = i
    })
    if (highest >= 0) this.showPoints(reveal, highest + 1)
  }

  // Done, replaced, or the session ended: stop the timer and put every point back
  endReveal() {
    const reveal = this.reveal
    if (!reveal) return
    this.reveal = null
    clearInterval(reveal.timer)
    if (!reveal.chart || !reveal.card.isConnected) return
    reveal.chart.data.datasets.forEach((set, i) => { set.data = reveal.original[i] })
    reveal.chart.update()
    reveal.card.dataset.jarvisRevealed = String(reveal.labels.length)
  }

  // ── Screen ───────────────────────────────────────────────────────────────────────────────────────────────────────

  setState(state) {
    this.state = state
    this.render()
  }

  render() {
    const [label, classes] = STATES[this.state]
    const off = this.state === "off"
    this.startTarget.classList.toggle("d-none", !off)
    this.endTarget.classList.toggle("d-none", off)
    if (this.hasFreshTarget) this.freshTarget.classList.toggle("d-none", off)
    this.emptyTarget.classList.toggle("d-none", !off)
    this.liveTarget.classList.toggle("d-none", off)
    this.stateTarget.classList.toggle("d-none", off)
    this.stateTarget.className = off ? "badge d-none" : `badge ${classes}`
    this.stateTarget.textContent = label || ""
    // The app's loader beside the badge while Jarvis is waiting on something (owner, 2026-12-18)
    if (this.hasWaitTarget) this.waitTarget.classList.toggle("d-none", !["connecting", "thinking", "lookup"].includes(this.state))
    this.talkTarget.classList.toggle("is-hearing", this.state === "hearing")
    this.talkTarget.classList.toggle("is-speaking", this.state === "speaking")
    this.element.dataset.jarvisState = this.state
  }

  // A new sitting starts on a clean screen: the floating window is kept across page changes, so without this the last sitting's answers,
  // charts and review cards stay up and a new conversation looks like the old one (owner, Dec 19, 2026). Finished deep answers and reviews
  // are still under Ready answers and My activity; the outbox (drafts waiting for approval) is left alone.
  newSittingScreen(chip) {
    this.clearCaptions()
    this.tilesTarget.replaceChildren()
    this.answerTarget.replaceChildren()
    this.chartTarget.replaceChildren()
    this.historyTarget.replaceChildren()
    if (this.hasDeepTarget) this.deepTarget.replaceChildren()
    this.showMessage("")
    if (this.hasPageRefTextTarget && chip) this.pageRefTextTarget.textContent = chip
  }

  // The header's "New conversation": the running sitting ends and a fresh one starts on this page, in the same click (the click is the
  // gesture the microphone needs)
  async newConversation() {
    if (this.state !== "off") await this.end()
    this.open()
    await this.start()
  }

  clearCaptions() {
    this.heardLabelTarget.textContent = "You said:"
    this.heardTarget.textContent = ""
    this.spokenTarget.textContent = ""
  }

  showMessage(text) {
    this.messageTarget.textContent = text
    this.messageTarget.classList.toggle("d-none", !text)
    if (text) this.open() // a floating panel that is showing a message (microphone refused...) must be visible
  }

  // ── Phase 5: ghost navigation and carry-over (design D71–D73) ─────────────────────────────────────────────────────

  bindPageEvents() {
    if (!this.floatingValue) return
    this.onTurboLoad ||= () => this.pageChanged()
    this.onPageHide ||= () => this.pageHide()
    document.addEventListener("turbo:load", this.onTurboLoad)
    window.addEventListener("pagehide", this.onPageHide)
  }

  unbindPageEvents() {
    if (this.onTurboLoad) document.removeEventListener("turbo:load", this.onTurboLoad)
    if (this.onPageHide) window.removeEventListener("pagehide", this.onPageHide)
  }

  // A Turbo visit landed: the window did not redraw, so the new page's reference is in the sibling element. The server re-checks it as the user.
  // The page is followed even with no sitting running: the next Start must be about THIS page, not the one the window was first drawn on
  // (owner, Dec 19, 2026: Jarvis reopened on a distribution started a sitting still limited to the investor page visited before).
  pageChanged() {
    const ref = document.querySelector("[data-jarvis-page-ref]")
    if (!ref) return
    this.pagePathValue = ref.dataset.pagePath || ""
    this.pageLabelValue = ref.dataset.pageLabel || ""
    this.pageTypeValue = ref.dataset.pageType || ""
    this.pageIdValue = ref.dataset.pageId || ""
    if (this.session) this.reportPage()
  }

  // A page that landed while the sitting was still starting had no session to report to: without this the sitting stays about the page left
  catchUpWithPage(startedOn) {
    if (this.pagePathValue !== startedOn) this.reportPage()
  }

  // The server re-points the "This page" limit at the new page's record (or drops it); the pill and the model follow
  async reportPage() {
    const response = await this.request("PATCH", `${this.sessionsUrlValue}/${this.session.id}/page`, this.pageParams())
    if (!response.ok || !this.session) return
    const scope = response.json.page_scope
    if (this.hasPageRefTextTarget && response.json.chip) this.pageRefTextTarget.textContent = response.json.chip
    this.showPageScope(scope)
    if (this.client) this.client.sendNote(scope ? `[Scope] The user moved to ${scope.label}. Lookups are ${scope.on ? "now limited to it" : "not limited to a record"}.` : "[Scope] The user moved to a page with no record; lookups are not limited to a record.")
  }

  // navigate_to: only a path that starts with a single "/" is opened, whatever the server said (design D71, card 5). It opens in a new
  // tab on every surface, so the sitting carries on here (owner, Dec 19, 2026: "All jarvis should work the same"). A voice answer can
  // arrive after the browser's click allowance has run out and the new tab is blocked: the panel then shows a link to it instead.
  openRecord(path, label) {
    if (typeof path !== "string" || !/^\/(?!\/)/.test(path)) return
    const tab = window.open(path, "_blank")
    if (tab) {
      tab.opener = null
      return
    }
    const link = document.createElement("a")
    link.href = path
    link.target = "_blank"
    link.rel = "noopener"
    link.dataset.jarvisOpenLink = ""
    link.textContent = `Open ${label || "the record"} ›`
    this.messageTarget.replaceChildren("The browser blocked the new tab: ", link)
    this.messageTarget.classList.remove("d-none")
  }

  // highlight: the server sent a key from its list; the selector is built here from that key only, never from model text. The page may still
  // be arriving after a navigate, so it looks for the element for a few seconds.
  ring(key) {
    const find = () => document.querySelector(`[data-jarvis-key="${CSS.escape(String(key))}"]`)
    let tries = 0
    const attempt = () => {
      const target = find()
      if (!target) return ++tries < 15 ? setTimeout(attempt, 200) : null
      target.classList.add("jv-ring")
      if (target.scrollIntoView) target.scrollIntoView({ block: "center", behavior: "smooth" })
      setTimeout(() => target.classList.remove("jv-ring"), RING_MS)
    }
    attempt()
  }

  // A full page load: keep the session on the server, let go of the microphone and socket, and remember the handle for the next page
  pageHide() {
    if (!this.session || this.reconnecting) return
    try {
      sessionStorage.setItem(RESUME_KEY, JSON.stringify({ id: this.session.id, model: this.session.model, expires_at: this.session.expires_at,
                                                          handle: this.client && this.client.resumeHandle, at: Date.now() }))
    } catch (error) { /* storage refused: no resume offered */ }
    this.keepResume = true
    this.teardown({ tellServer: false })
    this.keepResume = false
  }

  offerResume() {
    if (!this.floatingValue || !this.hasResumeTarget) return
    let saved = null
    try { saved = JSON.parse(sessionStorage.getItem(RESUME_KEY)) } catch (error) { saved = null }
    const left = saved ? RESUME_MS - (Date.now() - saved.at) : 0
    if (!saved || left <= 0) return this.clearResume()
    this.saved = saved
    this.resumeTarget.classList.remove("d-none")
    this.resumeTimer = setTimeout(() => this.clearResume(), left)
    this.open()
  }

  clearResume() {
    clearTimeout(this.resumeTimer)
    this.saved = null
    try { sessionStorage.removeItem(RESUME_KEY) } catch (error) { /* nothing stored */ }
    if (this.hasResumeTarget) this.resumeTarget.classList.add("d-none")
  }

  // Resume Jarvis: the click is the gesture the microphone needs. Same server session, a fresh token (counted against the reconnect cap)
  async resume() {
    const saved = this.saved
    if (!saved || this.state !== "off") return
    this.resumeTarget.classList.add("d-none")
    this.showMessage("")
    this.setState("connecting")
    try {
      if (this.clientValue === "fake") {
        const { FakeAudio } = await import("jarvis_test/fake_live_client")
        this.audio = new FakeAudio()
      } else {
        const { JarvisAudio } = await import("custom/jarvis_audio")
        this.audio = await JarvisAudio.open()
      }
    } catch (error) {
      this.teardown({ tellServer: false })
      return this.showMessage("Jarvis needs the microphone — allow it for this site and try again.")
    }
    const response = await this.post(`${this.sessionsUrlValue}/${saved.id}/reconnect`, { ...this.pageParams(), resume: 1 })
    if (response.status === 410) return this.sessionEnded()
    if (!response.ok) {
      this.teardown({ tellServer: false })
      return this.showMessage((response.json && response.json.error) || COULD_NOT_CONNECT)
    }
    const json = response.json
    this.session = { id: saved.id, model: json.model, system_instruction: json.system_instruction, tools: json.tools, expires_at: json.expires_at }
    this.turnSeq = 0
    this.turn = null
    try {
      await this.openClient(json.token, saved.handle)
    } catch (error) {
      this.teardown({ tellServer: true })
      return this.showMessage(COULD_NOT_CONNECT)
    }
    this.clearResume()
    const left = new Date(saved.expires_at).getTime() - Date.now()
    if (left > 0) this.expiryTimer = setTimeout(() => this.sessionEnded(), left)
    document.addEventListener("keydown", this.keyDown)
    document.addEventListener("keyup", this.keyUp)
    this.clearCaptions()
    this.setState("listening")
  }

  // ── Requests ─────────────────────────────────────────────────────────────────────────────────────────────────────

  post(url, body) {
    return this.request("POST", url, body)
  }

  async request(method, url, body, extra = {}) {
    const token = document.querySelector("meta[name='csrf-token']")
    try {
      const response = await fetch(url, {
        method,
        credentials: "same-origin",
        headers: { "Content-Type": "application/json", Accept: "application/json", "X-CSRF-Token": token ? token.content : "" },
        body: body === null ? undefined : JSON.stringify(body),
        ...extra
      })
      let json = null
      try { json = await response.json() } catch (error) { json = null }
      return { ok: response.ok, status: response.status, json }
    } catch (error) {
      return { ok: false, status: 0, json: null }
    }
  }
}
