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
// How long the panel waits, after the user lets go or a lookup returns, for Gemini to say anything before giving up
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
  static targets = ["start", "end", "talk", "state", "message", "empty", "live", "heard", "spoken", "answer", "history"]
  static values = { sessionsUrl: String, pagePath: String, pageLabel: String, pageType: String, pageId: String,
                    floating: Boolean, client: { type: String, default: "gemini" } }

  connect() {
    this.state = "off"
    this.session = null
    this.holding = false
    this.turn = null
    this.turnSeq = 0
    this.keyDown = this.keyDown.bind(this)
    this.keyUp = this.keyUp.bind(this)
    this.shortcut = this.shortcut.bind(this)
    // Alt+J works from the moment the page is up, whether or not a session is running
    document.addEventListener("keydown", this.shortcut)
    this.render()
  }

  disconnect() {
    document.removeEventListener("keydown", this.shortcut)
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
    if (this.floatingValue) this.element.classList.add("is-open")
  }

  close() {
    if (this.floatingValue) this.element.classList.remove("is-open")
  }

  // ── Start / end ───────────────────────────────────────────────────────────────────────────────────────────────────

  async start() {
    if (this.state !== "off") return
    this.showMessage("")
    this.setState("connecting")
    // Must happen inside the click: browsers allow audio and ask for the microphone only after a gesture
    try {
      if (this.clientValue !== "fake") {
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
    if (this.turn) this.turn.waitingForAnswer = false
  }

  // ── What Gemini sends ────────────────────────────────────────────────────────────────────────────────────────────

  heard(text) {
    this.ensureTurn()
    this.turn.heard += text
    this.turn.content = true
    this.heardTarget.textContent = this.turn.heard
  }

  spoken(text) {
    this.ensureTurn()
    this.answerStarted()
    this.turn.spoken += text
    this.turn.content = true
    this.spokenTarget.textContent = this.turn.spoken
  }

  audioIn(pcm) {
    this.ensureTurn()
    this.answerStarted()
    this.turn.content = true
    if (this.turn.releasedAt && this.turn.firstWordMs === null) this.turn.firstWordMs = Math.round(performance.now() - this.turn.releasedAt)
    if (this.audio) this.audio.play(pcm)
    if (!this.holding) this.setState("speaking")
  }

  // E15 — Gemini stopped talking because the user spoke over it: drop what is queued, hear the new question as a new turn
  interrupted() {
    if (this.audio) this.audio.flush()
    this.beginTurn()
    this.setState("hearing")
  }

  turnComplete() {
    // Gemini closes the model turn that made a tool call, then opens a new one for the answer once the lookup is back
    // (seen on the first real run). That first "complete" is not the end of the question: keep the turn open so the answer
    // is recorded with it, and keep showing Looking up / Thinking.
    if (this.turn && this.turn.waitingForAnswer) return
    clearTimeout(this.answerTimer)
    this.reportTurn()
    if (!this.holding) this.setState("listening")
  }

  async toolCalls(calls) {
    this.ensureTurn()
    this.turn.content = true
    this.turn.waitingForAnswer = true
    clearTimeout(this.answerTimer)
    this.setState("lookup")
    const seq = this.turn.seq
    const responses = await Promise.all(calls.map(call => this.relay(call, seq)))
    if (this.client && responses.length) {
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
    if (response.json.screen_html) this.showTable(response.json.screen_html)
    return { id: call.id, name: call.name, output: response.json.for_model }
  }

  // ── The answer table ─────────────────────────────────────────────────────────────────────────────────────────────

  // A new table replaces the last one; the last three earlier ones stay below as collapsed history
  showTable(html) {
    const previous = this.answerTarget.firstElementChild
    if (previous) this.addHistory(previous)
    const holder = document.createElement("div")
    holder.innerHTML = html // server-rendered, escaped (JarvisAnswerTable / _answer_table.html.erb)
    this.answerTarget.replaceChildren(...holder.childNodes)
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

  // ── Turns ────────────────────────────────────────────────────────────────────────────────────────────────────────

  ensureTurn() {
    if (!this.turn) this.beginTurn()
  }

  // A turn starts when the user starts to talk (or Gemini reports an interruption). A turn that has said or done something is
  // reported and replaced; one that is still untouched is reused, so a press followed by Gemini's own "interrupted" is one turn.
  beginTurn() {
    if (this.turn && !this.turn.content) return
    this.reportTurn()
    this.turnSeq += 1
    this.turn = { seq: this.turnSeq, heard: "", spoken: "", content: false, reported: false, releasedAt: null, firstWordMs: null }
  }

  reportTurn() {
    const turn = this.turn
    if (!turn || turn.reported || !turn.content || !this.session) return
    turn.reported = true
    const now = performance.now()
    this.post(`${this.sessionsUrlValue}/${this.session.id}/turns`, {
      turn_seq: turn.seq,
      heard_text: turn.heard,
      spoken_text: turn.spoken,
      first_word_ms: turn.firstWordMs,
      total_ms: turn.releasedAt ? Math.round(now - turn.releasedAt) : null
    })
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
    this.talkTarget.classList.toggle("is-hearing", this.state === "hearing")
    this.talkTarget.classList.toggle("is-speaking", this.state === "speaking")
    this.element.dataset.jarvisState = this.state
  }

  clearCaptions() {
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
