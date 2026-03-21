import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = [
    "list", "counter", "empty",
    "floorBtn", "doorBtn",
    "clearFloor", "clearDoor",
    "filterBody", "filterToggle", "chevron",
    "filterSummary", "activeIndicator"
  ]

  connect() {
    this.activeFloor  = null
    this.activeDoor   = null
    this.filtersOpen  = false
  }

  toggleFilters() {
    this.filtersOpen = !this.filtersOpen
    if (this.hasFilterBodyTarget) {
      this.filterBodyTarget.classList.toggle("hidden", !this.filtersOpen)
    }
    if (this.hasChevronTarget) {
      this.chevronTarget.style.transform = this.filtersOpen ? "rotate(180deg)" : ""
    }
  }

  filterFloor(event) {
    const value = event.currentTarget.dataset.floor
    this.activeFloor = this.activeFloor === value ? null : value
    this.#applyFilters()
  }

  filterDoor(event) {
    const value = event.currentTarget.dataset.door
    this.activeDoor = this.activeDoor === value ? null : value
    this.#applyFilters()
  }

  clearFloor() {
    this.activeFloor = null
    this.#applyFilters()
  }

  clearDoor() {
    this.activeDoor = null
    this.#applyFilters()
  }

  #applyFilters() {
    this.#updatePills()

    const cards = this.listTarget.querySelectorAll(".property-card")
    let visible = 0

    cards.forEach(card => {
      const floorMatch = !this.activeFloor || card.dataset.floor === this.activeFloor
      const doorMatch  = !this.activeDoor  || card.dataset.door  === this.activeDoor

      const show = floorMatch && doorMatch
      card.classList.toggle("hidden", !show)
      if (show) visible++
    })

    if (this.hasCounterTarget) {
      const total = cards.length
      const label = visible === total
        ? `${total} inmueble${total === 1 ? "" : "s"}`
        : `${visible} de ${total} inmueble${total === 1 ? "" : "s"}`
      this.counterTarget.textContent = label
    }

    if (this.hasEmptyTarget) {
      this.emptyTarget.classList.toggle("hidden", visible > 0)
      this.listTarget.classList.toggle("hidden", visible === 0)
    }
  }

  #updatePills() {
    this.floorBtnTargets.forEach(btn => {
      const active = btn.dataset.floor === this.activeFloor
      btn.classList.toggle("bg-blue-600",      active)
      btn.classList.toggle("border-blue-600",  active)
      btn.classList.toggle("text-white",        active)
      btn.classList.toggle("border-slate-200", !active)
      btn.classList.toggle("text-slate-600",   !active)
    })

    this.doorBtnTargets.forEach(btn => {
      const active = btn.dataset.door === this.activeDoor
      btn.classList.toggle("bg-blue-600",      active)
      btn.classList.toggle("border-blue-600",  active)
      btn.classList.toggle("text-white",        active)
      btn.classList.toggle("border-slate-200", !active)
      btn.classList.toggle("text-slate-600",   !active)
    })

    if (this.hasClearFloorTarget) {
      this.clearFloorTarget.classList.toggle("hidden", !this.activeFloor)
    }
    if (this.hasClearDoorTarget) {
      this.clearDoorTarget.classList.toggle("hidden", !this.activeDoor)
    }

    // Badge "activo" en la cabecera y ocultamos el summary cuando hay filtro
    const anyActive = !!(this.activeFloor || this.activeDoor)
    if (this.hasActiveIndicatorTarget) {
      this.activeIndicatorTarget.classList.toggle("hidden", !anyActive)
    }
    if (this.hasFilterSummaryTarget) {
      this.filterSummaryTarget.classList.toggle("hidden", anyActive)
    }
  }
}
