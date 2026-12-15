/**
 * Voice date input — adds a mic button next to a date field that listens for
 * spoken dates and fills the field. Uses the Web Speech API (Chrome/Edge).
 *
 * Works with the locale-date controller: sets both the visible display field
 * and the hidden ISO field via locale-date's commit() + formatIso().
 *
 * Supported spoken formats:
 *   "November 19 2026", "19th November 2026", "19 Nov 2026",
 *   "November 2026" (defaults to 1st), "2026" (defaults to Jan 1)
 */
import { Controller } from "@hotwired/stimulus";

export default class extends Controller {
  connect() {
    if (!("webkitSpeechRecognition" in window) && !("SpeechRecognition" in window)) return;

    this.localeDateEl = this.element.querySelector("[data-controller*='locale-date']");
    this.displayInput = this.localeDateEl?.querySelector("[data-locale-date-target='display']");
    if (!this.displayInput) return;

    this.listening = false;
    this.btn = this.createMicButton();
    this.displayInput.closest(".input-group")?.appendChild(this.btn);
  }

  disconnect() {
    if (this.recognition) this.recognition.abort();
    if (this.btn) this.btn.remove();
    if (this.friendlyEl) this.friendlyEl.remove();
  }

  /** @returns {HTMLButtonElement} */
  createMicButton() {
    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = "btn btn-outline-secondary";
    btn.innerHTML = '<i class="ti ti-microphone"></i>';
    btn.title = "Speak a date (e.g. November 19, 2026)";
    btn.dataset.bsToggle = "tooltip";
    btn.dataset.bsPlacement = "top";
    btn.addEventListener("click", () => this.toggle());
    return btn;
  }

  toggle() {
    this.listening ? this.stop() : this.start();
  }

  start() {
    const SR = window.SpeechRecognition || window.webkitSpeechRecognition;
    this.recognition = new SR();
    this.recognition.lang = "en-US";
    this.recognition.interimResults = false;
    this.recognition.maxAlternatives = 3;

    this.recognition.onresult = (event) => {
      for (let i = 0; i < event.results[0].length; i++) {
        const spoken = event.results[0][i].transcript.trim();
        const iso = this.parseDate(spoken);
        if (iso) {
          this.applyDate(iso);
          this.showFeedback(spoken, true);
          return;
        }
      }
      this.showFeedback(event.results[0][0].transcript.trim(), false);
    };

    this.recognition.onerror = () => this.setListening(false);
    this.recognition.onend = () => this.setListening(false);

    this.recognition.start();
    this.setListening(true);
  }

  stop() {
    if (this.recognition) this.recognition.stop();
    this.setListening(false);
  }

  /**
   * Sets the parsed date on both the locale-date display and hidden fields,
   * and shows a human-friendly label next to the input.
   * @param {string} iso - YYYY-MM-DD
   */
  applyDate(iso) {
    const localeCtrl = this.application.getControllerForElementAndIdentifier(
      this.localeDateEl, "locale-date"
    );
    if (localeCtrl) {
      localeCtrl.commit(iso);
      this.displayInput.value = localeCtrl.formatIso(iso);
      this.displayInput.classList.remove("is-invalid");
    } else {
      this.displayInput.value = iso;
      this.displayInput.dispatchEvent(new Event("change", { bubbles: true }));
    }
    this.showFriendlyDate(iso);
  }

  /**
   * Shows a human-readable date label below the input so the user can quickly
   * confirm the parsed date. E.g., "November 19, 2026".
   * @param {string} iso - YYYY-MM-DD
   */
  showFriendlyDate(iso) {
    if (this.friendlyEl) this.friendlyEl.remove();
    const [y, m, d] = iso.split("-").map(Number);
    const date = new Date(y, m - 1, d);
    const friendly = date.toLocaleDateString("en-US", {
      weekday: "long", year: "numeric", month: "long", day: "numeric"
    });
    this.friendlyEl = document.createElement("div");
    this.friendlyEl.className = "small text-success mt-1";
    this.friendlyEl.innerHTML = `<i class="ti ti-calendar-check me-1"></i>${friendly}`;
    this.element.appendChild(this.friendlyEl);
  }

  /** @param {boolean} val */
  setListening(val) {
    this.listening = val;
    this.btn.classList.toggle("btn-outline-secondary", !val);
    this.btn.classList.toggle("btn-danger", val);
    this.btn.innerHTML = val
      ? '<i class="ti ti-microphone"></i><span class="spinner-grow spinner-grow-sm ms-1"></span>'
      : '<i class="ti ti-microphone"></i>';
  }

  /**
   * Parses spoken text into YYYY-MM-DD.
   * @param {string} text
   * @returns {string|null}
   */
  parseDate(text) {
    const cleaned = text.replace(/,/g, "").replace(/\s+/g, " ").trim();
    const MONTHS = {
      january: 1, february: 2, march: 3, april: 4, may: 5, june: 6,
      july: 7, august: 8, september: 9, october: 10, november: 11, december: 12,
      jan: 1, feb: 2, mar: 3, apr: 4, jun: 6, jul: 7, aug: 8, sep: 9, oct: 10, nov: 11, dec: 12
    };

    let year, month, day;

    // "November 19 2026" / "Nov 19 26"
    const mdy = cleaned.match(/^(\w+)\s+(\d{1,2})(?:st|nd|rd|th)?\s+(\d{2,4})$/i);
    if (mdy && MONTHS[mdy[1].toLowerCase()]) {
      month = MONTHS[mdy[1].toLowerCase()];
      day = parseInt(mdy[2], 10);
      year = this.expandYear(parseInt(mdy[3], 10));
    }

    // "19th November 2026" / "30th August 26"
    if (!year) {
      const dmy = cleaned.match(/^(\d{1,2})(?:st|nd|rd|th)?\s+(\w+)\s+(\d{2,4})$/i);
      if (dmy && MONTHS[dmy[2].toLowerCase()]) {
        day = parseInt(dmy[1], 10);
        month = MONTHS[dmy[2].toLowerCase()];
        year = this.expandYear(parseInt(dmy[3], 10));
      }
    }

    // "November 2026" / "November 26" — default day to 1
    if (!year) {
      const my = cleaned.match(/^(\w+)\s+(\d{2,4})$/i);
      if (my && MONTHS[my[1].toLowerCase()]) {
        month = MONTHS[my[1].toLowerCase()];
        year = this.expandYear(parseInt(my[2], 10));
        day = 1;
      }
    }

    // "2026" — year only
    if (!year) {
      const yo = cleaned.match(/^(\d{2,4})$/);
      if (yo) { year = this.expandYear(parseInt(yo[1], 10)); month = 1; day = 1; }
    }

    if (!year || year < 1900 || year > 2100) return null;
    if (month < 1 || month > 12) return null;
    if (day < 1 || day > 31) return null;

    return `${year}-${String(month).padStart(2, "0")}-${String(day).padStart(2, "0")}`;
  }

  /**
   * Expands a 2-digit year to 4 digits. 00–49 → 2000–2049, 50–99 → 1950–1999.
   * 4-digit years pass through unchanged.
   * @param {number} y
   * @returns {number}
   */
  expandYear(y) {
    if (y >= 100) return y;
    return y <= 49 ? 2000 + y : 1900 + y;
  }

  /**
   * Shows feedback directly in the date input field.
   * Success: green border flash on the field (the parsed date is already visible via applyDate).
   * Failure: shows the unrecognized text in the input as a red placeholder so the user
   * sees what was heard and can correct it.
   * @param {string} spoken
   * @param {boolean} ok
   */
  showFeedback(spoken, ok) {
    if (this.feedbackTimeout) clearTimeout(this.feedbackTimeout);

    if (ok) {
      this.displayInput.classList.add("border-success");
      this.displayInput.style.boxShadow = "0 0 0 0.2rem rgba(25, 135, 84, 0.25)";
      this.feedbackTimeout = setTimeout(() => {
        this.displayInput.classList.remove("border-success");
        this.displayInput.style.boxShadow = "";
      }, 2000);
    } else {
      const original = this.displayInput.value;
      this.displayInput.value = `Could not parse: "${spoken}"`;
      this.displayInput.classList.add("border-danger", "text-danger");
      this.feedbackTimeout = setTimeout(() => {
        this.displayInput.value = original;
        this.displayInput.classList.remove("border-danger", "text-danger");
      }, 3000);
    }
  }
}
