import Sortable from "sortablejs"
import { BaseController } from "controllers/application"
import { shortcutBlocked, plainKey } from "util/keyboard"

const PANEL = "[data-card-panel-target~=panel]"

export default class extends BaseController {
  static targets = ["column"]
  static values = { failureMessage: String }

  initialize() {
    this.queue = []
    this.sending = false
  }

  connect() {
    this.sortables = this.columnTargets.map((column) =>
      Sortable.create(column, {
        group: "issue-board",
        draggable: "[data-role=issue]",
        forceFallback: true,
        delay: 150,
        delayOnTouchOnly: true,
        onStart: () => this.dispatch("drag-start"),
        onEnd: (event) => {
          this.swallowReleaseClick()
          this.dropped(event)
        },
      }),
    )
  }

  swallowReleaseClick() {
    const swallow = (event) => {
      event.preventDefault()
    }
    window.addEventListener("click", swallow, { capture: true, once: true })
    // A touch drag sends no release click, so without this timeout the
    // guard stays armed and swallows the next real click.
    setTimeout(() =>
      window.removeEventListener("click", swallow, { capture: true }),
    )
  }

  disconnect() {
    this.sortables.forEach((sortable) => sortable.destroy())
  }

  navigate(event) {
    if (shortcutBlocked(event) || event.shiftKey) return
    if (document.activeElement?.closest(PANEL)) return

    const key = plainKey(event)
    if (!["j", "k", "h", "l"].includes(key)) return

    const columns = this.columnTargets.map((column) => [
      ...column.querySelectorAll("[data-role=issue]"),
    ])
    const col = columns.findIndex((cards) =>
      cards.includes(document.activeElement),
    )
    event.preventDefault()
    if (col === -1) {
      if (key === "j" || key === "k") {
        columns.find((cards) => cards.length)?.[0]?.focus()
      }
      return
    }

    const row = columns[col].indexOf(document.activeElement)
    if (key === "j") {
      columns[col][row + 1]?.focus()
      this.revealLoader(columns[col])
    }
    if (key === "k") columns[col][row - 1]?.focus()
    if (key === "h" || key === "l") {
      this.focusBeside(columns, col, row, key === "h" ? -1 : 1)
    }
  }

  revealLoader(cards) {
    const last = cards[cards.length - 1]
    if (document.activeElement !== last) return

    const scroller = last.closest("[data-issue-board-target=column]")
      .parentElement
    if (scroller.querySelector("turbo-frame")) {
      scroller.scrollTop = scroller.scrollHeight
    }
  }

  pageRequest(event) {
    const list = event.currentTarget.previousElementSibling
    const cards = list.querySelectorAll("[data-role=issue]")
    const params = event.detail.url.searchParams
    if (cards.length) {
      params.set("after_id", cards[cards.length - 1].dataset.issueId)
    } else {
      params.delete("after")
    }
  }

  pageFailed(event) {
    if (event.type === "turbo:frame-missing") event.preventDefault()
    const failure = event.currentTarget.querySelector(
      "[data-role=page-failure]",
    )
    failure.hidden = false
  }

  retryPage(event) {
    const frame = event.currentTarget.closest("turbo-frame")
    frame.querySelector("[data-role=page-failure]").hidden = true
    frame.reload()
  }

  focusBeside(columns, col, row, step) {
    for (let i = col + step; i >= 0 && i < columns.length; i += step) {
      const cards = columns[i]
      if (cards.length === 0) continue

      cards[Math.min(row, cards.length - 1)].focus()
      return
    }
  }

  dropped({ item, from, to, oldIndex, newIndex }) {
    if (from === to && oldIndex === newIndex) return

    const params = {}
    if (from !== to) params.status = to.dataset.status
    const next = item.nextElementSibling
    const previous = item.previousElementSibling
    if (next) {
      Object.assign(params, { target_id: next.dataset.issueId, side: "before" })
    } else if (previous) {
      Object.assign(params, {
        target_id: previous.dataset.issueId,
        side: "after",
      })
    }
    item.focus()
    this.enqueue({ item, from, oldIndex, params })
  }

  enqueue(entry) {
    this.queue.push(entry)
    this.drain()
  }

  async drain() {
    if (this.sending) return

    this.sending = true
    while (this.queue.length > 0) {
      if (!(await this.send(this.queue[0]))) {
        this.fail()
        break
      }
      this.queue.shift()
    }
    this.sending = false
  }

  async send({ item, params }) {
    const token = document.querySelector("meta[name=csrf-token]")?.content
    try {
      const response = await fetch(item.dataset.positionUrl, {
        method: "PATCH",
        headers: { "X-CSRF-Token": token },
        body: new URLSearchParams(params),
      })
      return response.ok
    } catch {
      return false
    }
  }

  fail() {
    const entries = this.queue.splice(0).reverse()
    for (const { item, from, oldIndex } of entries) {
      item.remove()
      from.insertBefore(item, from.children[oldIndex] ?? null)
    }
    entries[entries.length - 1].item.focus()
    this.dispatch("show", {
      target: window,
      prefix: "flash",
      detail: { type: "alert", text: this.failureMessageValue },
    })
  }
}
