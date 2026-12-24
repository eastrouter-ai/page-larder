// Joins the page's channel and passes messages between it and Elm. All the rest of the page is Elm.
import { Socket } from "phoenix"

const app = window.Elm.Main.init({ node: document.getElementById("elm") })
const toElm = (name, payload) => app.ports.fromServer.send({ name, payload })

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

// The button of Parts.copy. The clipboard is there only with https or on this computer, and a browser can refuse it. The
// older way may still work.
const copy = async (text) => {
  try {
    await navigator.clipboard.writeText(text)
    return true
  } catch {
    // On to the older way.
  }
  const area = document.createElement("textarea")
  area.value = text
  area.style.position = "fixed"
  document.body.append(area)
  area.select()
  const done = document.execCommand("copy")
  area.remove()
  return done
}
document.addEventListener("click", async (event) => {
  const button = event.target.closest("[data-copy]")
  if (!button) return
  const says = button.nextElementSibling
  says.textContent = (await copy(button.dataset.copy)) ? "Copied" : "Copying did not work"
  button.focus()
  setTimeout(() => (says.textContent = ""), 3000)
})

const channel = socket.channel(document.body.dataset.topic, {})
const lost = () => toElm("connection:lost", {})
channel.onError(lost)
// Everything the server sends by itself; "phx_" and "chan_" are Phoenix's own messages.
channel.onMessage = (event, payload) => {
  if (!event.startsWith("phx_") && !event.startsWith("chan_")) toElm(event, payload)
  return payload
}
// Also called after every reconnect, with what join/3 returns then.
channel.join().receive("ok", (page) => toElm("connection:joined", page)).receive("error", lost)

app.ports.toServer.subscribe(({ name, payload }) => {
  // The prefix keeps it apart from the fields of the server's reply.
  const answer = (how, reply) => toElm(`${name}:${how}`, { ...reply, "connection:sent": payload })
  channel
    .push(name, payload)
    .receive("ok", (reply) => answer("ok", reply))
    .receive("error", (reply) => answer("error", reply))
    .receive("timeout", () => answer("error", { message: "The server did not answer. Please try again." }))
})
