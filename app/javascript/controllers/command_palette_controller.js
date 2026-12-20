import { BaseController } from "controllers/application"
import { isTest } from "util/rails_env"

const SEARCH_PAUSE_MS = 200
const TEST_SEARCH_PAUSE_MS = 50
const MODE_COMMANDS = { "--add-parent": "parent", "--add-link": "link" }
const CTRL_NAVIGATION_KEYS = { j: "ArrowDown", k: "ArrowUp" }

function navigationKey(event) {
  const ctrlOnly = event.ctrlKey && !event.metaKey && !event.altKey &&
    !event.shiftKey
  return (ctrlOnly && CTRL_NAVIGATION_KEYS[event.key]) || event.key
}

export default class extends BaseController {
  static targets = [
    "query", "results", "chip", "parentResults", "parentHint",
    "linkChip", "linkResults", "linkHint", "linkType"
  ]
  static values = { url: String, parentUrl: String, linkUrl: String }

  connect() {
    this.filterActions()
  }

  command(event) {
    const mode = MODE_COMMANDS[event.command]
    if (!mode) return
    if (!this.element.open) this.element.showModal()
    this.enterMode(mode)
  }

  // Turbo's morph removes the open attribute but leaves a modal dialog in
  // the top layer, which blocks the whole page.
  dismiss() {
    if (this.element.open) this.element.close()
  }

  enterMode(mode) {
    const { chip, pane, hint } = this.modeElements(mode)
    this.clearSearch()
    this.resultsTarget.hidden = true
    chip.hidden = false
    pane.hidden = false
    hint.hidden = false
    if (mode === "link") this.linkTypeTarget.value = "blocks"
    this.queryTarget.focus()
    this.activate(null)
  }

  leaveMode() {
    for (const mode of ["parent", "link"]) {
      const { chip, pane } = this.modeElements(mode)
      if (chip) chip.hidden = true
      if (pane) pane.hidden = true
    }
  }

  exitMode() {
    this.clearSearch()
    this.leaveMode()
    this.resultsTarget.hidden = false
    this.filterActions()
  }

  modeElements(mode) {
    if (mode === "link") {
      return {
        chip: this.hasLinkChipTarget && this.linkChipTarget,
        pane: this.hasLinkResultsTarget && this.linkResultsTarget,
        hint: this.hasLinkHintTarget && this.linkHintTarget,
        url: this.linkUrlValue
      }
    }
    return {
      chip: this.hasChipTarget && this.chipTarget,
      pane: this.hasParentResultsTarget && this.parentResultsTarget,
      hint: this.hasParentHintTarget && this.parentHintTarget,
      url: this.parentUrlValue
    }
  }

  search() {
    clearTimeout(this.pending)
    // Removing src cancels only a reply that has not arrived. Turbo still
    // renders one that has, so dropStaleRender skips it.
    this.frame.removeAttribute("src")
    this.frame.innerHTML = ""
    if (this.mode) {
      const blank = this.queryTarget.value.trim() === ""
      this.modeElements(this.mode).hint.hidden = !blank
      if (blank) return
    } else {
      this.filterActions()
    }
    const pause = isTest() ? TEST_SEARCH_PAUSE_MS : SEARCH_PAUSE_MS
    this.pending = setTimeout(() => this.load(), pause)
  }

  changeLinkType() {
    this.queryTarget.focus()
    this.search()
  }

  load() {
    const base = this.mode ? this.modeElements(this.mode).url : this.urlValue
    const url = new URL(base, window.location.origin)
    url.searchParams.set("query", this.queryTarget.value)
    if (this.mode === "link") {
      url.searchParams.set("type", this.linkTypeTarget.value)
    }
    this.frame.src = url.toString()
  }

  dropStaleRender(event) {
    const { render } = event.detail
    event.detail.render = (frame, newFrame) => {
      if (frame.hasAttribute("src")) render(frame, newFrame)
    }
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
    } else if (
      key === "Backspace" && this.mode && this.queryTarget.value === ""
    ) {
      event.preventDefault()
      this.exitMode()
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
    if (this.mode) this.exitMode()
    this.clearSearch()
    this.filterActions()
  }

  clearSearch() {
    clearTimeout(this.pending)
    this.queryTarget.value = ""
    // Turbo 2.0 cancels the frame's in-flight fetch when its src is removed.
    // Without this, a slow response renders into the closed palette.
    this.frame.removeAttribute("src")
    this.frame.innerHTML = ""
  }

  get active() {
    return this.element.querySelector("[data-active]")
  }

  get mode() {
    if (this.hasChipTarget && !this.chipTarget.hidden) return "parent"
    if (this.hasLinkChipTarget && !this.linkChipTarget.hidden) return "link"
    return null
  }

  get resultScope() {
    return this.mode ? this.modeElements(this.mode).pane : this.element
  }

  get visibleResults() {
    const rows = this.resultScope.querySelectorAll("[data-role=palette-result]")
    return [...rows].filter((element) => !element.hidden)
  }

  get frame() {
    return this.resultScope.querySelector("turbo-frame")
  }
}
