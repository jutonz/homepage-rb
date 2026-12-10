import { BaseController } from "controllers/application"
import { isTest } from "util/rails_env"

const SEARCH_PAUSE_MS = 200
const TEST_SEARCH_PAUSE_MS = 50
const CTRL_NAVIGATION_KEYS = { j: "ArrowDown", k: "ArrowUp" }

function navigationKey(event) {
  const ctrlOnly = event.ctrlKey && !event.metaKey && !event.altKey &&
    !event.shiftKey
  return (ctrlOnly && CTRL_NAVIGATION_KEYS[event.key]) || event.key
}

export default class extends BaseController {
  static targets = ["query", "results"]
  static values = { url: String }

  connect() {
    this.filterActions()
  }

  search() {
    clearTimeout(this.pending)
    this.frame.innerHTML = ""
    this.filterActions()
    const pause = isTest() ? TEST_SEARCH_PAUSE_MS : SEARCH_PAUSE_MS
    this.pending = setTimeout(() => this.load(), pause)
  }

  load() {
    const url = new URL(this.urlValue, window.location.origin)
    url.searchParams.set("query", this.queryTarget.value)
    this.frame.src = url.toString()
  }

  filterActions() {
    const query = this.queryTarget.value.trim().toLowerCase()
    this.element.querySelectorAll("[data-palette-action]").forEach((link) => {
      const label = link.dataset.paletteAction.toLowerCase()
      link.hidden = !label.includes(query)
    })
    this.activate(this.visibleResults[0])
  }

  navigate(event) {
    const results = this.visibleResults
    const index = results.indexOf(this.active)
    const key = navigationKey(event)
    if (key === "ArrowDown") {
      event.preventDefault()
      this.activate(results[Math.min(index + 1, results.length - 1)])
    } else if (key === "ArrowUp") {
      event.preventDefault()
      this.activate(results[Math.max(index - 1, 0)])
    } else if (key === "Enter") {
      event.preventDefault()
      const target = this.active
      target?.click()
    }
  }

  frameLoaded() {
    if (!this.visibleResults.includes(this.active)) {
      this.activate(this.visibleResults[0])
    }
  }

  activate(result) {
    this.element.querySelectorAll("[data-active]")
      .forEach((element) => delete element.dataset.active)
    if (result) result.dataset.active = ""
  }

  reset() {
    clearTimeout(this.pending)
    this.queryTarget.value = ""
    // Turbo 2.0 cancels the frame's in-flight fetch when its src is removed.
    // Without this, a slow response renders into the closed palette.
    this.frame.removeAttribute("src")
    this.frame.innerHTML = ""
    this.filterActions()
  }

  get active() {
    return this.element.querySelector("[data-active]")
  }

  get visibleResults() {
    return [...this.element.querySelectorAll("[data-role=palette-result]")]
      .filter((element) => !element.hidden)
  }

  get frame() {
    return this.element.querySelector("turbo-frame")
  }
}
