import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["addressTab", "rcTab", "addressPanel", "rcPanel"]
  static values  = { activeTab: String }

  connect() {
    if (this.activeTabValue === "rc") this.showRc()
  }

  showAddress() {
    this.addressPanelTarget.classList.remove("hidden")
    this.rcPanelTarget.classList.add("hidden")
    this.#activateTab(this.addressTabTarget)
    this.#deactivateTab(this.rcTabTarget)
  }

  showRc() {
    this.rcPanelTarget.classList.remove("hidden")
    this.addressPanelTarget.classList.add("hidden")
    this.#activateTab(this.rcTabTarget)
    this.#deactivateTab(this.addressTabTarget)
  }

  uppercaseRc(event) {
    const pos = event.target.selectionStart
    event.target.value = event.target.value.toUpperCase()
    event.target.setSelectionRange(pos, pos)
  }

  #activateTab(tab) {
    tab.classList.add("text-blue-600", "border-blue-600", "bg-slate-50")
    tab.classList.remove("text-slate-500", "border-transparent", "hover:text-slate-700")
  }

  #deactivateTab(tab) {
    tab.classList.remove("text-blue-600", "border-blue-600", "bg-slate-50")
    tab.classList.add("text-slate-500", "border-transparent", "hover:text-slate-700")
  }
}
