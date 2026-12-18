import { Turbo } from "@hotwired/turbo-rails"
import { refreshPage } from "util/page_refresh"

function syncPanel(board, panelId, panel) {
  const old = document.getElementById(panelId)
  if (!panel) old?.remove()
  else if (old) Turbo.morphElements(old, panel)
  else board.append(panel)
}

function reanchorPanel(panelId, card) {
  const panel = document.getElementById(panelId)
  const indicator = card.querySelector("[data-role=blocked-indicator]")
  if (!panel || !indicator) return

  panel.hidePopover()
  panel.showPopover({ source: indicator })
}

Turbo.StreamActions.place_card = function () {
  const board = document.getElementById(this.getAttribute("board"))
  if (!board) return

  const column = document.getElementById(this.target)
  const previousId = this.getAttribute("previous-card")
  const previous = previousId && document.getElementById(previousId)
  const placeable =
    column && (!previousId || previous?.parentElement === column)
  if (!placeable) return refreshPage()

  const [card, panel] = this.templateContent.children
  const panelId = this.getAttribute("panel")
  const wasOpen = document
    .getElementById(panelId)
    ?.matches(":popover-open")
  const old = document.getElementById(card.id)
  old?.remove()
  if (previous) previous.after(card)
  else column.prepend(card)
  syncPanel(board, panelId, panel)
  if (wasOpen) reanchorPanel(panelId, card)
}

Turbo.StreamActions.update_blockers = function () {
  const board = document.getElementById(this.getAttribute("board"))
  const card = document.getElementById(this.target)
  if (!board || !card) return

  const [fresh, panel] = this.templateContent.children
  Turbo.morphElements(card, fresh)
  syncPanel(board, this.getAttribute("panel"), panel)
}
