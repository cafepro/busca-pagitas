import { Controller } from "@hotwired/stimulus"

// Tom Select is loaded as a UMD global via <script> tag in the layout.
const TomSelect = globalThis.TomSelect

export default class extends Controller {
  static targets = ["provincia", "municipio", "muniCode", "calle", "tipoVia"]

  // Tom Select instances
  #provinciaTs    = null
  #municipioTs    = null

  // Autocomplete state
  #debounceTimer  = null
  #activeIndex    = -1

  connect() {
    this.#initProvinciaSelect()
    this.#initMunicipioSelect()

    // Restore municipalities when the form re-renders after a validation error
    const province = this.provinciaTarget.value
    const preselected = this.municipioTarget.dataset.preselected
    if (province && preselected) {
      this.loadMunicipios(preselected)
    }

    // Street autocomplete: listen to input on the calle field
    if (this.hasCalleTarget) {
      this.calleTarget.setAttribute("autocomplete", "off")
      this.calleTarget.addEventListener("input",   this.#onCalleInput)
      this.calleTarget.addEventListener("keydown", this.#onCalleKeydown)
      this.calleTarget.addEventListener("blur",    this.#onCalleBlur)
    }
  }

  disconnect() {
    this.#provinciaTs?.destroy()
    this.#municipioTs?.destroy()
    this.#closeSuggestions()
    if (this.hasCalleTarget) {
      this.calleTarget.removeEventListener("input",   this.#onCalleInput)
      this.calleTarget.removeEventListener("keydown", this.#onCalleKeydown)
      this.calleTarget.removeEventListener("blur",    this.#onCalleBlur)
    }
  }

  // ── Province / municipality ─────────────────────────────────────────────

  async loadMunicipios(preselect = null) {
    const province = this.provinciaTarget.value

    this.#municipioTs.disable()
    this.#municipioTs.clear(true)
    this.#municipioTs.clearOptions()

    if (!province) {
      this.#municipioTs.enable()
      return
    }

    try {
      const response = await fetch(`/municipalities?province=${encodeURIComponent(province)}`)
      const munis = await response.json()

      const target = preselect || this.municipioTarget.dataset.preselected || ""

      this.#municipioTs.addOptions(
        munis.map(m => ({ value: m.name, text: this.#capitalize(m.name), ine_code: m.ine_code }))
      )

      if (target) {
        this.#municipioTs.setValue(target, true)
      }

      this.#syncMuniCode()
    } catch {
      // leave empty on error
    } finally {
      this.#municipioTs.enable()
    }
  }

  #syncMuniCode() {
    const value  = this.#municipioTs.getValue()
    const option = this.#municipioTs.options[value]
    if (this.hasMuniCodeTarget) {
      this.muniCodeTarget.value = option?.ine_code || ""
    }
  }

  #initProvinciaSelect() {
    this.#provinciaTs = new TomSelect(this.provinciaTarget, {
      allowEmptyOption: true,
      create: false,
      placeholder: this.provinciaTarget.options[0]?.text || "",
      onChange: () => this.loadMunicipios()
    })
  }

  #initMunicipioSelect() {
    this.#municipioTs = new TomSelect(this.municipioTarget, {
      allowEmptyOption: true,
      create: false,
      placeholder: this.municipioTarget.options[0]?.text || "",
      onChange: () => this.#syncMuniCode()
    })
  }

  // ── Street name autocomplete ────────────────────────────────────────────

  #onCalleInput = () => {
    clearTimeout(this.#debounceTimer)
    const q = this.calleTarget.value.trim()
    if (q.length < 2) { this.#closeSuggestions(); return }
    this.#debounceTimer = setTimeout(() => this.#fetchSuggestions(q), 280)
  }

  #onCalleKeydown = (e) => {
    const list = this.#suggestionList()
    if (!list) return
    const items = list.querySelectorAll("[data-suggestion]")
    if (!items.length) return

    if (e.key === "ArrowDown") {
      e.preventDefault()
      this.#activeIndex = Math.min(this.#activeIndex + 1, items.length - 1)
      this.#highlightItem(items)
    } else if (e.key === "ArrowUp") {
      e.preventDefault()
      this.#activeIndex = Math.max(this.#activeIndex - 1, 0)
      this.#highlightItem(items)
    } else if (e.key === "Enter" && this.#activeIndex >= 0) {
      e.preventDefault()
      items[this.#activeIndex]?.click()
    } else if (e.key === "Escape") {
      this.#closeSuggestions()
    }
  }

  // Small delay on blur lets a click on a suggestion fire first
  #onCalleBlur = () => {
    setTimeout(() => this.#closeSuggestions(), 150)
  }

  async #fetchSuggestions(q) {
    const provincia = this.provinciaTarget.value || ""
    const municipio = this.#municipioTs?.getValue() || ""

    if (!provincia || !municipio) { this.#closeSuggestions(); return }

    // Show a loading placeholder on the first fetch for this municipality
    // (the Catastro index is cached after the first call, so subsequent fetches are instant)
    this.#renderLoading()

    const url = `/street_suggestions?q=${encodeURIComponent(q)}&provincia=${encodeURIComponent(provincia)}&municipio=${encodeURIComponent(municipio)}`

    try {
      const res  = await fetch(url)
      const data = await res.json()
      this.#renderSuggestions(data)
    } catch {
      this.#closeSuggestions()
    }
  }

  #renderLoading() {
    // Only show loading if there's no list yet
    if (this.#suggestionList()) return
    const list = document.createElement("ul")
    list.id = "street-suggestions-list"
    list.className = [
      "absolute z-50 w-full bg-white border border-slate-200 rounded-xl shadow-lg",
      "mt-1 py-2 px-4 text-sm text-slate-400 italic"
    ].join(" ")
    list.textContent = "Buscando calles…"
    const wrapper = this.calleTarget.closest(".relative") || this.calleTarget.parentElement
    wrapper.style.position = "relative"
    wrapper.appendChild(list)
  }

  #renderSuggestions(suggestions) {
    this.#closeSuggestions()
    if (!suggestions.length) return

    this.#activeIndex = -1

    const list = document.createElement("ul")
    list.id = "street-suggestions-list"
    list.className = [
      "absolute z-50 w-full bg-white border border-slate-200 rounded-xl shadow-lg",
      "mt-1 max-h-56 overflow-y-auto text-sm"
    ].join(" ")

    suggestions.forEach((s) => {
      const li = document.createElement("li")
      li.setAttribute("data-suggestion", "")
      li.className = "px-4 py-2 cursor-pointer hover:bg-blue-50 text-slate-700"
      li.textContent = s.label
      li.addEventListener("mousedown", (e) => {
        e.preventDefault() // prevent blur before click
        this.#applySuggestion(s)
      })
      list.appendChild(li)
    })

    // Position the list relative to the calle input's wrapper
    const wrapper = this.calleTarget.closest(".relative") || this.calleTarget.parentElement
    wrapper.style.position = "relative"
    wrapper.appendChild(list)
  }

  #applySuggestion(suggestion) {
    this.calleTarget.value = suggestion.name

    // Also set tipo_via selector if we can map it
    if (suggestion.via_type_code && this.hasTipoViaTarget) {
      this.tipoViaTarget.value = suggestion.via_type_code
    }

    this.#closeSuggestions()
    this.calleTarget.focus()
  }

  #closeSuggestions() {
    this.#suggestionList()?.remove()
    this.#activeIndex = -1
  }

  #suggestionList() {
    return document.getElementById("street-suggestions-list")
  }

  #highlightItem(items) {
    items.forEach((el, i) => {
      el.classList.toggle("bg-blue-100", i === this.#activeIndex)
      el.classList.toggle("text-blue-800", i === this.#activeIndex)
    })
    items[this.#activeIndex]?.scrollIntoView({ block: "nearest" })
  }

  // ── Helpers ─────────────────────────────────────────────────────────────

  #capitalize(str) {
    return str.charAt(0).toUpperCase() + str.slice(1).toLowerCase()
  }
}
