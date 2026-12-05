import { Turbo } from "@hotwired/turbo-rails"
import { BaseController } from "controllers/application"
import { shortcutBlocked, plainKey, altArrow } from "util/keyboard"

export default class extends BaseController {
  static targets = ["row", "failure"]
  static values = { previousId: String, nextId: String }

  initialize() {
    this.queue = []
    this.sending = false
    this.locked = false
    this.refreshEdge = null
  }

  move(event) {
    if (shortcutBlocked(event) || event.shiftKey) return

    const key = plainKey(event)
    if (key !== "j" && key !== "k") return
    if (this.rowTargets.length === 0) return

    event.preventDefault()
    const last = this.rowTargets.length - 1
    const index = this.rowTargets.indexOf(document.activeElement)
    if (index === -1) {
      this.rowTargets[0].focus()
    } else if (key === "j") {
      this.rowTargets[Math.min(index + 1, last)].focus()
    } else {
      this.rowTargets[Math.max(index - 1, 0)].focus()
    }
  }

  reorder(event) {
    if (shortcutBlocked(event) || this.locked) return

    const direction = altArrow(event)
    if (direction === null) return

    const index = this.rowTargets.indexOf(document.activeElement)
    if (index === -1) return

    const row = this.rowTargets[index]
    const up = direction === "up"
    const neighbor = this.rowTargets[up ? index - 1 : index + 1]
    const edgeId = up ? this.previousIdValue : this.nextIdValue
    if (!neighbor && edgeId === "") return

    event.preventDefault()
    const side = up ? "before" : "after"
    if (neighbor) {
      this.swapWithNeighbor(row, neighbor, up)
      const targetId = neighbor.dataset.issueId
      this.enqueue({ row, side, targetId, neighbor, up })
    } else {
      this.locked = true
      const edge = up ? "first" : "last"
      this.enqueue({ row, side, targetId: edgeId, edge })
    }
  }

  swapWithNeighbor(row, neighbor, up) {
    if (up) neighbor.before(row)
    else neighbor.after(row)
    row.focus()
  }

  enqueue(entry) {
    this.queue.push(entry)
    this.drain()
  }

  async drain() {
    if (this.sending) return

    this.sending = true
    while (this.queue.length > 0) {
      const entry = this.queue[0]
      if (!(await this.send(entry))) {
        this.fail()
        break
      }
      this.queue.shift()
      if (entry.edge) this.refreshEdge = entry.edge
    }
    this.sending = false
    if (this.refreshEdge) this.refresh()
  }

  async send(entry) {
    const token = document.querySelector("meta[name=csrf-token]")?.content
    try {
      const response = await fetch(entry.row.dataset.positionUrl, {
        method: "PATCH",
        headers: { "X-CSRF-Token": token },
        body: new URLSearchParams({
          target_id: entry.targetId,
          side: entry.side,
        }),
      })
      return response.ok
    } catch {
      return false
    }
  }

  fail() {
    const entries = this.queue.splice(0).reverse()
    for (const { row, neighbor, up } of entries) {
      if (!neighbor) continue
      if (up) neighbor.after(row)
      else neighbor.before(row)
    }
    this.locked = false
    entries[0].row.focus()
    document.body.append(this.failureTarget.content.cloneNode(true))
  }

  refresh() {
    const edge = this.refreshEdge
    this.refreshEdge = null
    document.addEventListener(
      "turbo:load",
      () => {
        this.locked = false
        const rows = this.rowTargets
        rows[edge === "last" ? rows.length - 1 : 0]?.focus()
      },
      { once: true },
    )
    Turbo.visit(location.href, { action: "replace" })
  }
}
