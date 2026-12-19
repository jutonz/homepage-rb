import { Turbo } from "@hotwired/turbo-rails"
import { refreshPage } from "util/page_refresh"

function panelIds(action) {
  return action.getAttribute("panels").split(" ")
}

function syncPanel(board, panelId, panel) {
  const old = document.getElementById(panelId)
  if (!panel) old?.remove()
  else if (old) Turbo.morphElements(old, panel)
  else board.append(panel)
}

function syncPanels(board, ids, template) {
  ids.forEach((id) => syncPanel(board, id, template.getElementById(id)))
}

function reanchorPanel(panelId, card) {
  const panel = document.getElementById(panelId)
  const trigger = card.querySelector(`[data-card-panel-id-param="${panelId}"]`)
  if (!panel || !trigger) return

  panel.hidePopover()
  panel.showPopover({ source: trigger })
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

  const template = this.templateContent
  const card = template.firstElementChild
  const ids = panelIds(this)
  const open = ids.filter((id) =>
    document.getElementById(id)?.matches(":popover-open"),
  )
  const old = document.getElementById(card.id)
  old?.remove()
  if (previous) previous.after(card)
  else column.prepend(card)
  syncPanels(board, ids, template)
  open.forEach((id) => reanchorPanel(id, card))
}

Turbo.StreamActions.update_card = function () {
  const board = document.getElementById(this.getAttribute("board"))
  const card = document.getElementById(this.target)
  if (!board || !card) return

  const template = this.templateContent
  Turbo.morphElements(card, template.firstElementChild)
  syncPanels(board, panelIds(this), template)
}
