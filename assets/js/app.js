// Joins the page's channel and passes messages between it and Elm. All the rest of the page is Elm.
import { Socket } from "phoenix"
import { listen, run, start } from "./reading.js"
import "./motion.js"

// The account bar comes from the server, because it has a form with a token. Elm says where it belongs.
customElements.define("larder-account", class extends HTMLElement {
  connectedCallback() {
    const bar = document.getElementById("account")
    if (!bar || this.childElementCount) return
    // Whoever is trying it out is told so on top, on a phone too.
    if (bar.dataset.trying === "true") {
      this.classList.add("account-trying")
      this.hidden = this.classList.contains("account-below")
      this.classList.remove("account-top")
    }
    this.append(bar.content.cloneNode(true))
  }
})

const app = window.Elm.Main.init({ node: document.getElementById("elm") })
const toElm = (name, payload) => app.ports.fromServer.send({ name, payload })
listen(toElm)

// The token is good for a minute, so every lost connection fetches a new one. Phoenix keeps trying until one works.
let token = document.body.dataset.token
const socket = new Socket("/socket", { authToken: () => token })
socket.onClose(async () => {
  try {
    const now = await (await fetch("/socket-token")).json()
    if (now.topic === document.body.dataset.topic) token = now.token
    // Logged out, or logged in as somebody else, in this tab or another: show what is right now.
    else location.reload()
  } catch {
    // The server is away.
  }
})
socket.connect()

const channel = socket.channel(document.body.dataset.topic, {})
const lost = () => toElm("connection:lost", {})
channel.onError(lost)
// Everything the server sends by itself; "phx_" and "chan_" are Phoenix's own messages.
channel.onMessage = (event, payload) => {
  if (!event.startsWith("phx_") && !event.startsWith("chan_")) toElm(event, payload)
  return payload
}
// Also called after every reconnect, with what join/3 returns then.
let first = true
channel
  .join()
  .receive("ok", (page) => {
    toElm("connection:joined", page)
    if (first) start()
    first = false
  })
  .receive("error", lost)

// What to say when no answer comes. A change may have reached the server, and only the reply was lost.
const silent = (name) => {
  if (["page:save", "page:paste", "search"].includes(name))
    return "The server did not answer. What you typed is still here. Try again."
  if (["page:open", "export"].includes(name)) return "The server did not answer. Nothing was changed. Try again."
  return "The server did not answer. Your change may or may not have been made. Try again."
}

app.ports.toServer.subscribe(({ name, payload }) => {
  // Not for the server: what only the browser can do.
  if (name.startsWith("dom:")) return run(name, payload)
  // The prefix keeps it apart from the fields of the server's reply.
  const answer = (how, reply) => toElm(`${name}:${how}`, { ...reply, "connection:sent": payload })
  channel
    .push(name, payload)
    .receive("ok", (reply) => answer("ok", reply))
    .receive("error", (reply) => answer("error", reply))
    .receive("timeout", () => answer("error", { message: silent(name) }))
})
