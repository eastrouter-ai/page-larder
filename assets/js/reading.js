// What Elm can't do itself: the browser's history, scrolling, the keyboard's focus, and telling what the window shows of
// a text. Elm asks with "dom:<name>", and hears "dom:<name>" back. The rules of reading are in Place.elm.
// Import this before motion.js: its observer then runs first, and a screen is scrolled back before anything travels.

let toElm = () => {}
const find = (selector) => document.querySelector(selector)
// Elm draws with the next frame.
const drawn = (then) => requestAnimationFrame(() => requestAnimationFrame(then))
const calm = matchMedia("(prefers-reduced-motion: reduce)")
const ease = () => (calm.matches ? "instant" : "smooth")
const jumpTo = (top) => scrollTo({ top, behavior: "instant" })

// The history. Every step remembers how far it was scrolled.
let n = history.state?.n ?? 0
const ys = {}
let back = null
history.scrollRestoration = "manual"

const push = (url, route) => {
  const full = route.q ? url + encodeURIComponent(route.q) : url
  ys[n] = scrollY
  if (full === location.pathname + location.search) return history.replaceState({ n, route }, "", full)
  n += 1
  history.pushState({ n, route }, "", full)
}

addEventListener("popstate", (event) => {
  ys[n] = scrollY
  n = event.state?.n ?? 0
  back = ys[n] ?? 0
  toElm("dom:popped", event.state?.route ?? { view: "library" })
  drawn(() => {
    if (back !== null && !find(".reader")) jumpTo(back)
    back = null
  })
})

// The text being read. Opening is not reading: nothing is told until somebody has scrolled 8 px.
let started = null
let moved = false
let front = null

const line = () => innerHeight * Number(find("article.text")?.dataset.line ?? 0.33)

const look = (reset) => {
  const text = find("article.text")
  if (!text) return
  // A heading is nobody's place.
  const sentences = [...text.querySelectorAll(".s")].filter((sentence) => !sentence.closest("h2"))
  // The last one that begins above the line. They come in the order of the window, so it can be halved.
  let low = 0
  let high = sentences.length - 1
  let at = 0
  const limit = line() + 4
  while (scrollY > 4 && low <= high) {
    const middle = (low + high) >> 1
    if (sentences[middle].getBoundingClientRect().top <= limit) {
      at = middle
      low = middle + 1
    } else high = middle - 1
  }
  front = sentences[at]
  at = Number(front?.dataset.s ?? 0)
  const end = text.getBoundingClientRect().bottom <= innerHeight + 2
  toElm("dom:reading", { at, end, y: scrollY, h: innerHeight, time: Date.now(), reset })
}

const settle = () => {
  started = scrollY
  look(true)
}

// The program is about to move the text: what that scrolls is not reading.
const still = (then = () => {}) => {
  started = null
  moved = false
  drawn(() => {
    then()
    requestAnimationFrame(settle)
  })
}

// The sentence in front stays where it is while everything around it changes.
const keeping = (sentence) => {
  if (!sentence || scrollY <= 200) return drawn(() => look(true))
  const top = sentence.getBoundingClientRect().top
  drawn(() => {
    scrollBy({ top: sentence.getBoundingClientRect().top - top, behavior: "instant" })
    look(true)
  })
}

document.addEventListener("change", (event) => {
  if (event.target.name === "size" || event.target.name === "width") keeping(front)
}, true)

// The panel for marking must not lie on the chosen sentence.
const clearPanel = (sentence, behavior) => {
  const panel = find(".panel")
  if (!sentence || !panel) return
  const under = sentence.getBoundingClientRect().bottom + 20 - (innerHeight - panel.offsetHeight)
  if (under > 0) scrollBy({ top: under, behavior })
}

let wide = innerWidth
addEventListener("resize", () => {
  if (innerWidth === wide) return
  wide = innerWidth
  if (!front?.isConnected) return
  if (scrollY > 200) jumpTo(front.getBoundingClientRect().top + scrollY - line())
  const chosen = find(".s.is-picked, .is-changing .s")
  if (chosen) clearPanel(chosen, "instant")
  look(true)
})

// Out of sight, or something else is open in its place.
let over = false
const addressGone = () => {
  const field = find("#address")
  const now = field ? field.getBoundingClientRect().bottom < 0 : !!find(".library:not(.highlights, .is-empty)")
  if (now !== over) toElm("dom:over", { over: (over = now) })
}

let waiting = false
addEventListener("scroll", () => {
  if (waiting) return
  waiting = true
  requestAnimationFrame(() => {
    waiting = false
    if (!find(".reader")) return addressGone()
    if (!moved) {
      if (started === null || Math.abs(scrollY - started) < 8) return
      moved = true
    }
    look(false)
  })
}, { passive: true })

addEventListener("keydown", (event) => {
  if (event.key !== "Escape") return
  // Some browsers empty a search field with this key. Closing it keeps what was typed.
  if (event.target.type === "search" && find(".library .sort")) event.preventDefault()
  toElm("dom:escape", { paste: !!event.target.closest?.(".paste") })
})

// A press beside the settings of the text closes them.
addEventListener("click", (event) => {
  if (find(".look.is-open") && !event.target.closest(".look, .look-open")) toElm("dom:lookaway", {})
}, true)

const added = (nodes, selector) => {
  for (const node of nodes) {
    if (node.nodeType !== 1) continue
    const found = node.matches(selector) ? node : node.querySelector(selector)
    if (found) return found
  }
  return null
}

new MutationObserver((records) => {
  const nodes = records.flatMap((record) => [...record.addedNodes])
  const screen = added(nodes, "[data-screen]")
  if (screen) {
    over = false
    document.title = screen.dataset.title ? `${screen.dataset.title} · page-larder` : "page-larder"
    if (screen.matches(".reader")) jumpTo(0)
    else if (back !== null) jumpTo(back)
    back = null
  }
  if (added(nodes, "article.text")) {
    started = null
    moved = false
    drawn(settle)
    // Where lines end is known for good once the fonts are there.
    if (document.fonts.status !== "loaded")
      document.fonts.ready.then(() => {
        const place = find('article.text [data-arrive="scroll"]')
        if (place && !moved) jumpTo(place.getBoundingClientRect().top + scrollY - line())
        if (!moved) settle()
      })
  }
}).observe(document.documentElement, { childList: true, subtree: true })

const commands = {
  push: ({ url, route }) => push(url, route),
  replace: ({ url, route }) => history.replaceState({ n, route }, "", url),
  back: () => {
    if (n > 0) return history.back()
    push("/", { view: "library" })
    toElm("dom:popped", { view: "library" })
  },
  top: () => drawn(() => jumpTo(0)),
  measure: () => look(false),
  focus: ({ selector }) =>
    drawn(() => {
      const element = find(selector)
      if (!element) return
      element.focus({ preventScroll: true })
      if (selector === "#keep" || selector.startsWith("#s-")) element.scrollIntoView({ block: "nearest", behavior: "instant" })
    }),
  reveal: ({ selector }) =>
    drawn(() => {
      find(selector)?.focus({ preventScroll: true })
      find(selector)?.scrollIntoView({ block: "center", behavior: "instant" })
    }),
  clear: ({ s }) => drawn(() => clearPanel(find(`#s-${s}`), ease())),
  // Whether the address field is out of sight, told anew: a refused save may find it there.
  gone: () =>
    drawn(() => {
      over = null
      addressGone()
    }),
  // The form for pasting has to be seen down to its button.
  paste: () =>
    drawn(() => {
      const row = find(".paste .row")
      if (row && row.getBoundingClientRect().bottom > innerHeight - 16)
        scrollTo({ top: find(".save").getBoundingClientRect().top + scrollY - 12, behavior: ease() })
    }),
  goto: ({ s }) =>
    still(() => {
      const target = find(`#s-${s}`) ?? find(".end")
      if (target) jumpTo(target.getBoundingClientRect().top + scrollY - line())
    }),
  still: () => still(),
}

export const run = (name, payload) => commands[name.slice(4)]?.(payload)

export const listen = (send) => {
  toElm = send
}

// Opens what the address names, once the pages are there.
export const start = () => {
  const query = new URLSearchParams(location.search)
  const number = (name) => (query.has(name) ? Number.parseInt(query.get(name), 10) || 0 : undefined)
  const route = history.state?.route ?? {
    view: query.has("p") ? "reader" : query.get("view") === "highlights" ? "highlights" : "library",
    p: number("p"),
    q: query.get("q") ?? undefined,
    b: number("b"),
    s: number("s"),
    h: number("h"),
  }
  history.replaceState({ n, route }, "")
  if (route.view !== "library" || route.q) toElm("dom:popped", route)
}
