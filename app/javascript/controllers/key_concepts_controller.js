import { Controller } from "@hotwired/stimulus"

// The "Key concepts" popup (shared/_key_concepts): Previous and Next around a Bootstrap carousel. Bootstrap's own
// data-bs-slide buttons can't be used: on the last slide Next is "Got it" and closes the popup, and Bootstrap would try
// to move the carousel on the same click.
export default class extends Controller {
  static targets = ["carousel", "previous", "next", "nextLabel", "nextArrow"]
  static values = { next: String, done: String }

  connect() {
    this.index = 0
  }

  // The popup can arrive in a frame that loads later (the fund page's Loans tab), after the page's tooltips were set up
  open() {
    this.element.dispatchEvent(new CustomEvent("tooltip:reinit", { bubbles: true }))
  }

  previous() {
    this.carousel.prev()
  }

  next() {
    this.atEnd(this.index) ? bootstrap.Modal.getInstance(this.element).hide() : this.carousel.next()
  }

  // Before the carousel moves, whichever button or dot moved it
  show(event) {
    this.index = event.to
    this.previousTarget.disabled = this.index === 0
    this.nextLabelTarget.textContent = this.atEnd(this.index) ? this.doneValue : this.nextValue
    this.nextArrowTarget.hidden = this.atEnd(this.index)
    // A long slide leaves the popup scrolled down
    this.element.scrollTop = 0
  }

  // Opened again, it starts from the beginning
  reset() {
    this.carousel.to(0)
  }

  atEnd(index) {
    return index === this.carouselTarget.querySelectorAll(".carousel-item").length - 1
  }

  get carousel() {
    return bootstrap.Carousel.getOrCreateInstance(this.carouselTarget)
  }
}
