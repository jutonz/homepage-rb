import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  connect() {
    this.dialog.addEventListener("close", this.handleClose)
  }

  disconnect() {
    this.dialog.removeEventListener("close", this.handleClose)
    document.removeEventListener("turbo:before-render", this.handleBeforeRender)
  }

  open() {
    this.dialog.showModal()
  }

  close() {
    this.dialog.close()
  }

  closeBeforeNextRender() {
    document.addEventListener("turbo:before-render", this.handleBeforeRender, {
      once: true,
    })
  }

  cancelCloseIfSubmitFailed({ detail: { success } }) {
    if (success) return

    document.removeEventListener("turbo:before-render", this.handleBeforeRender)
  }

  handleBeforeRender = () => this.close()

  handleClose = () => {}

  get dialog() {
    return this.element.querySelector("dialog")
  }
}
