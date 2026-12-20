import { Controller } from "@hotwired/stimulus"
import { ctrlArrowKey } from "util/keyboard"

const ACTION = "[data-tag-search-result-action]"

export default class extends Controller {
  static targets = ["results", "query", "result"]
  static values = { keepQuery: Boolean }

  resultTargetConnected() {
    if (!this.active) this.activate(this.resultTargets[0])
  }

  resultTargetDisconnected(row) {
    if (row.dataset.active === undefined) return
    this.activate(this.resultTargets.find((other) => other !== row))
  }

  clearQuery() {
    this.queryTarget.value = ""
    this.queryTarget.focus()
  }

  navigate(event) {
    const key = ctrlArrowKey(event) ?? event.key
    if (key === "ArrowDown" || key === "ArrowUp") {
      event.preventDefault()
      this.move(key === "ArrowDown" ? 1 : -1)
    } else if (key === "Enter") {
      this.applyActive(event)
    }
  }

  move(step) {
    const rows = this.resultTargets
    const index = rows.indexOf(this.active)
    this.activate(rows[Math.min(Math.max(index + step, 0), rows.length - 1)])
  }

  applyActive(event) {
    const action = this.active?.querySelector(ACTION)
    if (!action) return

    event.preventDefault()
    action.click()
    if (!this.keepQueryValue) this.clearQuery()
    this.activate(this.resultTargets[0])
  }

  activate(row) {
    this.resultTargets.forEach((other) => delete other.dataset.active)
    if (row) row.dataset.active = ""
  }

  get active() {
    return this.resultTargets.find((row) => row.dataset.active !== undefined)
  }
}
