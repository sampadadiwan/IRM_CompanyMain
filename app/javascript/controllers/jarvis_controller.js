import { Controller } from "@hotwired/stimulus"

// Jarvis voice panel on the dashboard (add-jarvis-voice-spike, design card ① Panel; business-rules § 6).
//
// Owns the panel's states, hold-to-talk, the captions, the relay of Gemini's tool calls to Rails, the answer table swap, the
// turn reports and the one reconnect. It knows nothing about Gemini's wire format (custom/gemini_live_client.js) or about audio
// signal handling (custom/jarvis_audio.js, public/jarvis/pcm_worklet.js).
//
// Untrusted text (what the user said, what Jarvis said) goes into the page with textContent only. The one piece of HTML ever
// inserted is `screen_html` from POST tool_calls, which the server rendered with every value escaped.

const SESSION_ENDED = "Jarvis session ended — click Start Jarvis to continue."
const LOST = "Jarvis lost the connection — reconnecting…"
const OFF = "Jarvis is off"
const COULD_NOT_CONNECT = "Jarvis couldn't connect — try again"
const NO_ANSWER = "Jarvis didn't answer — hold Space and ask again."
const HISTORY_KEPT = 3
// D23, E177 — a typed question is at most this long. The text box has no maxlength: a box that silently stops accepting letters hides why; the panel says so instead
// add-jarvis-slow-brain D49 — 2,000 everywhere, the Support Assistant's limit and words (SupportAssistantLimits::TOO_LONG)
const QUESTION_MAX = 2000
const QUESTION_TOO_LONG = "Question is too long (2,000 characters at most)"
// How long the panel waits, after the user lets go or a lookup returns, for Gemini to say anything before giving up
// A turn is reported this long after Gemini says the model turn is complete, so an answer that carries on after an early
// turnComplete (owner's real sitting: "…414.9 crore rupees, with a" became a turn of its own) is still one turn.
const QUIET_MS = 1500
const ANSWER_WAIT_MS = 30000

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

// H7/E14: Space talks only when focus is not somewhere Space already means something
function spaceIsForTyping(element) {
  if (!element || element === document.body || element === document.documentElement) return false
  return !!element.closest("input, textarea, select, button, a, summary, [contenteditable], [role='button']")
}

export default class extends Controller {
  static targets = ["start", "end", "talk", "state", "message", "empty", "live", "heard", "heardLabel", "spoken", "answer", "history", "tiles", "chart", "outbox", "pageRef", "pageScope",
                    "question", "questionError", "speak", "deep", "dig", "size", "wait", "briefing", "ready", "readyButton"]
  static values = { sessionsUrl: String, pagePath: String, pageLabel: String, pageType: String, pageId: String,
                    floating: Boolean, client: { type: String, default: "gemini" } }

  connect() {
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
    this.render()
    // add-jarvis-wow card ③: the dashboard panel is always showing, so its briefing card is fetched now; the floating one when it opens
    if (!this.floatingValue) this.loadBriefing()
  }

  disconnect() {
    document.removeEventListener("keydown", this.shortcut)
    window.removeEventListener("outbox:outcome", this.outboxOutcome)
    if (this.deepObserver) this.deepObserver.disconnect()
    this.stopPlay()
    // Leaving the page (Turbo visit) ends the session: no microphone or socket is left behind
    if (this.session) this.teardown({ tellServer: true })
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
    // E26 — Esc ends a running session and closes the floating panel
    if (event.key === "Escape") {
      if (this.state !== "off") this.end()
      else this.close()
    }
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

  // The floating panel is hidden until opened; the dashboard card is always showing
  open() {
    if (this.floatingValue) {
      this.element.classList.add("is-open")
      this.loadBriefing()
    }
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

  close() {
    if (!this.floatingValue) return
    this.element.classList.remove("is-open")
    this.setExpanded(false)
  }

  // The floating window's expand button: most of the screen for wide tables and charts, or back to the corner. The session
  // and the mic are untouched.
  toggleSize() {
    this.setExpanded(!this.element.classList.contains("is-expanded"))
  }

  setExpanded(expanded) {
    this.element.classList.toggle("is-expanded", expanded)
    if (!this.hasSizeTarget) return
    this.sizeTarget.setAttribute("aria-pressed", String(expanded))
    this.sizeTarget.title = expanded ? "Shrink" : "Expand"
    this.sizeTarget.setAttribute("aria-label", expanded ? "Shrink Jarvis" : "Expand Jarvis")
    this.sizeTarget.querySelector("i").className = expanded ? "ti ti-arrows-minimize" : "ti ti-arrows-maximize"
  }

  // ── Start / end ───────────────────────────────────────────────────────────────────────────────────────────────────

  async start() {
    if (this.state !== "off") return
    this.showMessage("")
    this.setState("connecting")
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

    const response = await this.post(this.sessionsUrlValue, this.pageParams())
    if (!response.ok) {
      this.teardown({ tellServer: false })
      return this.showMessage((response.json && response.json.error) || COULD_NOT_CONNECT)
    }
    this.session = response.json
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
  }

  // The page the panel is on, sent as the Support Assistant window sends it. The server re-checks all of it as the user
  pageParams() {
    const params = { page_path: this.pagePathValue, page_label: this.pageLabelValue }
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
      if (this.holding) event.preventDefault()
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
    this.press()
  }

  keyUp(event) {
    if (event.code !== "Space" || !this.holding) return
    event.preventDefault()
    this.release()
  }

  press(event) {
    if (event && event.cancelable) event.preventDefault()
    if (!this.client || this.holding || !["listening", "speaking", "thinking", "lookup", "hearing"].includes(this.state)) return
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
    if (this.audio) this.audio.stopCapture()
    this.turn.releasedAt = performance.now()
    this.client.activityEnd()
    this.setState("thinking")
    this.awaitAnswer()
  }

  // ── Typed questions (D23) ────────────────────────────────────────────────────────────────────────────────────────

  // Enter sends, Shift+Enter is a new line; a key press while an input method is composing is not Enter
  questionKey(event) {
    if (event.key !== "Enter" || event.shiftKey || event.isComposing) return
    event.preventDefault()
    this.sendTyped()
  }

  // Sends the text box as a question over the same Live socket: the same session, tools, limits and record, marked as typed
  sendTyped() {
    if (!this.client || this.holding || !["listening", "speaking", "thinking", "lookup"].includes(this.state)) return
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
    this.client.sendText(text)
    this.routeQuestion(text)
    this.setState("thinking")
    this.awaitAnswer()
  }

  // D39, E262 — after a confirmation Jarvis is told, as text, what the server did. Only while a session is open: with none, the result stays on
  // screen only. It is the server's own sentence (X-Outbox-Outcome); the model is told never to say "sent" without it.
  outboxOutcome(event) {
    const text = event.detail && event.detail.text
    if (!text || !this.client || !this.session || !["listening", "speaking", "thinking", "lookup"].includes(this.state)) return
    clearTimeout(this.answerTimer)
    if (this.audio) this.audio.flush()
    this.beginTurn()
    this.clearCaptions()
    this.turn.inputMode = "text"
    this.turn.heard = `Outbox update: ${text}`
    this.turn.content = true
    this.turn.releasedAt = performance.now()
    this.heardLabelTarget.textContent = "App update:"
    this.heardTarget.textContent = text
    this.client.sendText(`Outbox update: ${text}`)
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

  answerStarted() {
    clearTimeout(this.answerTimer)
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
    this.turn.spoken += text
    this.turn.content = true
    this.spokenTarget.textContent = this.turn.spoken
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
    this.setState("lookup")
    const seq = this.turn.seq
    const responses = await Promise.all(calls.map(call => this.relay(call, seq)))
    if (this.client && responses.length) {
      // t2: the lookups are back and sent on to the model
      if (this.turn) this.turn.toolsDoneAt = performance.now()
      this.client.sendToolResponses(responses)
      this.awaitAnswer()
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
    if (response.json.screen_html) this.showScreen(response.json.slot, response.json.screen_html)
    return { id: call.id, name: call.name, output: response.json.for_model }
  }

  // ── The answer: tiles, table (or comparison) and chart ───────────────────────────────────────────────────────────

  // screen_html is built by Rails from the server's own lookup rows with every value escaped (JarvisAnswerTable, JarvisPivot,
  // JarvisAnswerChart, JarvisKpiTiles). `slot` says where it goes: tiles above, table and chart side by side below.
  showScreen(slot, html) {
    if (slot === "deep") return this.showDeep(html)
    if (slot === "tiles") return this.fill(this.tilesTarget, html)
    // The Outbox cards (drafted batch, Approve card) stay until the next Outbox card replaces them: a new question must not remove an approval the
    // person is about to use
    if (slot === "outbox") return this.hasOutboxTarget ? this.fill(this.outboxTarget, html) : null
    if (slot === "chart") return this.fill(this.chartTarget, html) // a new chart replaces the last: the chart-renderer controller connects as it is inserted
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
    if (previous) this.addHistory(previous)
    this.fill(this.answerTarget, html)
  }

  // E178 — a new question clears the tiles and the chart; the table it answered moves to the history
  clearScreen() {
    this.tilesTarget.replaceChildren()
    this.chartTarget.replaceChildren()
    const previous = this.answerTarget.firstElementChild
    if (previous) {
      this.addHistory(previous)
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
    if (!response.ok || !response.json) return
    // The card is HTML the server built from the offer or the run, with every value escaped
    if (response.json.card_html) this.showDeep(response.json.card_html)
    // Gemini is told the offer's id as a note, so a spoken yes can name it; no reply is asked for
    if (response.json.offer_id && !dig && this.client && this.client.sendNote) {
      this.client.sendNote(`App note, not from the user, do not answer it: deep dive offer ${response.json.offer_id} is open. If the user agrees, call approve_deep_dive with offer_id ${response.json.offer_id}.`)
    }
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

  closeReady() {
    this.stopPlay()
    this.readyTarget.replaceChildren()
    if (this.hasReadyButtonTarget) this.readyButtonTarget.setAttribute("aria-expanded", "false")
  }

  // One answer from the list (or the "Open answer" line on the progress card): its card replaces the list, and opening it marks it delivered
  async openReady(event) {
    const { jarvisUrl, jarvisDeliveredUrl } = event.currentTarget.dataset
    const response = await this.request("GET", jarvisUrl, null)
    if (!response.ok || !response.json) return
    this.fill(this.readyTarget, response.json.card_html)
    this.markDelivered(jarvisDeliveredUrl)
    this.open()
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
    const now = performance.now()
    this.post(`${this.sessionsUrlValue}/${this.session.id}/turns`, {
      turn_seq: turn.seq,
      heard_text: turn.heard,
      spoken_text: turn.spoken,
      first_word_ms: turn.firstWordMs,
      total_ms: turn.releasedAt ? Math.round(now - turn.releasedAt) : null,
      input_mode: turn.inputMode,
      outcome: turn.outcome,
      ...this.toolTimings(turn)
    })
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
    this.endReading()
    document.removeEventListener("keydown", this.keyDown)
    document.removeEventListener("keyup", this.keyUp)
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
    this.setState("off")
    // A plain end closes a floating panel; a message set afterwards by the caller (microphone refused...) reopens it
    this.close()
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
