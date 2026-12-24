import { BaseController } from "controllers/application"

const STREAM_TYPE = "text/vnd.turbo-stream.html"
const RESPONSE_GRACE_MS = 1000

export default class extends BaseController {
  connect() {
    this.held = []
    this.submissions = new Set()
    this.responses = []
    this.waiting = false
  }

  hold(event) {
    const stream = event.target
    if (stream.target !== this.element.id) return
    if (!this.waiting && !this.popoverOpen()) return

    event.preventDefault()
    this.held.push([stream, event.detail.render])
  }

  track(event) {
    const settled = new Promise((resolve) => {
      event.target.addEventListener("turbo:submit-end", ({ detail }) => {
        const type = detail.fetchResponse?.contentType ?? ""
        if (type.startsWith(STREAM_TYPE)) this.expectResponse(resolve)
        else resolve()
      }, { once: true })
    })
    this.submissions.add(settled)
    settled.then(() => this.submissions.delete(settled))
  }

  expectResponse(resolve) {
    this.responses.push(resolve)
    setTimeout(() => {
      if (!this.responses.includes(resolve)) return

      this.responses = this.responses.filter((other) => other !== resolve)
      resolve()
    }, RESPONSE_GRACE_MS)
  }

  awaitResponse(event) {
    const stream = event.target
    if (stream.target === this.element.id || !this.responses.length) return
    if (!this.element.contains(document.getElementById(stream.target))) return

    const settle = this.responses.shift()
    const render = event.detail.render
    event.detail.render = async (...args) => {
      try {
        await render(...args)
      } finally {
        settle()
      }
    }
  }

  prepare(event) {
    if (event.newState === "closed") this.waiting = true
  }

  async release(event) {
    if (event.newState !== "closed") return
    if (this.popoverOpen()) return

    this.waiting = true
    try {
      await Promise.all(this.submissions)
    } finally {
      this.waiting = false
    }
    if (this.popoverOpen()) return

    const held = this.held
    this.held = []
    // Turbo has already removed the stream element. It still renders,
    // because it finds its target through ownerDocument.
    for (const [stream, render] of held) await render(stream)
  }

  popoverOpen() {
    return this.element.querySelector(":popover-open") !== null
  }
}
