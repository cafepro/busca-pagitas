import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["source", "icon", "check"]

  copy() {
    const text = this.sourceTarget.dataset.value || this.sourceTarget.textContent.trim()
    navigator.clipboard.writeText(text).then(() => this.#showConfirmation())
  }

  #showConfirmation() {
    if (this.hasIconTarget)  this.iconTarget.classList.add("hidden")
    if (this.hasCheckTarget) this.checkTarget.classList.remove("hidden")

    setTimeout(() => {
      if (this.hasIconTarget)  this.iconTarget.classList.remove("hidden")
      if (this.hasCheckTarget) this.checkTarget.classList.add("hidden")
    }, 1500)
  }
}
