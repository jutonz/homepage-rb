import { BaseController } from "controllers/application"
import { shortcutBlocked, plainKey } from "util/keyboard"

const GRACE_MS = 200
const CARD = "[data-role=issue]"
const PANEL = "[data-role=blockers-panel]"
const INDICATOR = "[data-role=blocked-indicator]"

export default class extends BaseController {
  static targets = ["panel"]

  initialize() {
    this.timer = null
    this.hoveredCard = null
    this.pinned = null
  }

  disconnect() {
    clearTimeout(this.timer)
  }

  show(event) {
    this.open(this.panelNamed(event.params.id), event.currentTarget, false)
  }

  pin(event) {
    event.preventDefault()
    event.stopPropagation()
    this.open(this.panelNamed(event.params.id), event.currentTarget, true)
  }

  keep() {
    clearTimeout(this.timer)
  }

  hideSoon(event) {
    const panel = event.currentTarget.matches(PANEL)
      ? event.currentTarget
      : this.panelNamed(event.params.id)
    clearTimeout(this.timer)
    this.timer = setTimeout(() => {
      if (this.pinned !== panel) this.close(panel)
    }, GRACE_MS)
  }

  track(event) {
    this.hoveredCard = event.target.closest(CARD)
  }

  untrack(event) {
    const card = event.target.closest(CARD)
    if (card && !card.contains(event.relatedTarget)) this.hoveredCard = null
  }

  key(event) {
    if (shortcutBlocked(event) || event.shiftKey) return
    if (plainKey(event) !== "b") return
    if (document.activeElement?.closest(PANEL)) return

    const card = [this.hoveredCard, document.activeElement?.closest(CARD)]
      .find((it) => it?.isConnected && it.querySelector(INDICATOR))
    if (!card) return

    const indicator = card.querySelector(INDICATOR)

    const panel = this.panelTargets.find(
      (it) => it.dataset.blockersIssueId === card.dataset.issueId,
    )
    event.preventDefault()
    this.open(panel, indicator, true)
    panel.querySelector("a")?.focus()
  }

  navigate(event) {
    const panel = event.currentTarget
    if (event.key === "Escape") {
      event.preventDefault()
      this.close(panel)
      this.cardFor(panel)?.focus()
      return
    }

    if (event.shiftKey) return

    const step = { j: 1, k: -1 }[plainKey(event)]
    if (!step) return

    event.preventDefault()
    const rows = [...panel.querySelectorAll("a")]
    const next = rows.indexOf(document.activeElement) + step
    rows[Math.min(Math.max(next, 0), rows.length - 1)].focus()
  }

  leave(event) {
    const panel = event.currentTarget
    if (this.pinned !== panel) return
    if (panel.contains(event.relatedTarget)) return

    this.close(panel)
  }

  closeAll() {
    clearTimeout(this.timer)
    this.panelTargets.forEach((panel) => this.close(panel))
  }

  open(panel, indicator, pinned) {
    clearTimeout(this.timer)
    if (panel.matches(":popover-open")) {
      if (pinned) this.pinned = panel
      return
    }

    panel.showPopover({ source: indicator })
    this.pinned = pinned ? panel : null
  }

  close(panel) {
    if (this.pinned === panel) this.pinned = null
    if (panel.matches(":popover-open")) panel.hidePopover()
  }

  panelNamed(id) {
    return this.panelTargets.find((panel) => panel.id === id)
  }

  cardFor(panel) {
    return this.element.querySelector(
      `${CARD}[data-issue-id='${panel.dataset.blockersIssueId}']`,
    )
  }
}
