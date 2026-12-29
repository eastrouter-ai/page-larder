/* page-larder: movement that CSS can't do alone.

   What it does: when a sentence is opened (the big one in the library, one in the search results, a highlight), every word of it
   travels from where it was to where it stands in the text. Back to the library it travels the other way.

   What it touches: the classes `is-arriving` and `is-entering` on <html>, the class `is-passing` and the
   CSS variables --dx, --dy, --k, --wait, --fan, --out, --in on the words of that sentence, the class `is-crossed` and --clear on what they pass over.
   It never adds, removes or rewrites elements. Load it before the program, so that it can look at the page before a press changes it.

   What the page has to offer:
     a[data-travel="self"]         this link holds the sentence that will travel
     a[data-travel=".selector"]    the sentence is in the element with this selector
     [data-arrive]                 the same sentence on the next screen. Each word is a <span class="w">, the caret is <i class="caret">
     [data-arrive="scroll"]        the same, and the page is scrolled so that the sentence stands a third down the window
     [data-screen]                 the outermost element of a screen, new for every screen
   Without this file everything works; the screens just change without the travel. */
(() => {
  const root = document.documentElement;
  const calm = matchMedia('(prefers-reduced-motion: reduce)');
  const TRAVEL = 480, LATEST = 280, HOLD = 1500, LINE = .33, STEP = 20;
  // Everything that comes up around the sentence and could lie in its way
  const AROUND = '.head, .look, .text > :not(.has-place), .has-place .s, .has-place .remarks, .end, .stopped-label, .stopped-facts, .tools, .sort, .pages, .foot';
  let held = null, timer = 0;
  // cubic-bezier(a, 0, c, 1) as a function: how far the way is done at a share x of the time. Without a and c it is --e-travel.
  const ease = (x, a = .6, c = .2) => { let l = 0, r = 1, t = x; for (let i = 0; i < 16; i++) { t = (l + r) / 2; if (3 * (1 - t) ** 2 * t * a + 3 * (1 - t) * t * t * c + t ** 3 < x) l = t; else r = t; } return 3 * (1 - t) * t * t + t ** 3; };

  // The words of an element and where each of them is, also when a word is cut by a <mark>.
  function measure(el) {
    const walk = document.createTreeWalker(el, NodeFilter.SHOW_TEXT), parts = [];
    let all = '', n;
    while (n = walk.nextNode()) { parts.push([all.length, n]); all += n.data; }
    const at = i => { let k = parts.length - 1; while (parts[k][0] > i) k--; return [parts[k][1], i - parts[k][0]]; };
    const words = [];
    for (const m of all.matchAll(/\S+/g)) {
      const r = document.createRange(), [a, i] = at(m.index), [b, j] = at(m.index + m[0].length - 1);
      r.setStart(a, i); r.setEnd(b, j + 1); words.push(r.getBoundingClientRect());
    }
    const c = el.querySelector('.caret');
    return { words, text: all.replace(/\s+/g, ' ').trim(), caret: c && c.getBoundingClientRect() };
  }

  function hold(el) {
    const box = el && el.getBoundingClientRect(), seen = box && box.bottom > 0 && box.top < innerHeight;
    held = seen && !calm.matches ? { ...measure(el), until: performance.now() + HOLD } : null;
  }

  addEventListener('click', e => {
    if (e.metaKey || e.ctrlKey || e.shiftKey || e.button) return;
    const link = e.target.closest?.('[data-travel]');
    if (!link) return;
    const v = link.dataset.travel;
    hold(v === 'self' ? link : document.querySelector(v));
  }, true);
  addEventListener('popstate', () => hold(document.querySelector('.is-here') || document.querySelector('.stopped [data-arrive]')));

  function finish(cls, ms) {
    clearTimeout(timer);
    timer = setTimeout(() => { root.classList.remove(cls); document.querySelectorAll('.is-crossed').forEach(el => el.classList.remove('is-crossed')); }, ms);
  }

  function arrive(target) {
    if (target.dataset.arrive === 'scroll') {
      const y = target.getBoundingClientRect().top + scrollY - innerHeight * LINE;
      scrollTo({ top: Math.max(0, y), behavior: 'instant' });
    }
    const from = held && performance.now() < held.until ? held : null;
    held = null;
    const box = target.getBoundingClientRect();
    if (!from || !from.words.length || !target.querySelector('.w') || from.text !== target.textContent.replace(/\s+/g, ' ').trim() || // another sentence: nothing to travel
      box.bottom < 0 || box.top > innerHeight) return false;
    root.classList.remove('is-entering', 'is-arriving');
    void root.offsetWidth;
    root.classList.add('is-arriving'); // the words stand at their ends now, whatever else was moving them
    const pieces = [...target.querySelectorAll('.w')], caret = target.querySelector('.caret');
    const jobs = pieces.map((el, i) => {
      const r = document.createRange(); r.selectNodeContents(el);
      return { el, box: el.getBoundingClientRect(), now: r.getBoundingClientRect(), was: from.words[Math.min(i, from.words.length - 1)] };
    });
    // Words that share a line before and after go together. The groups leave one after another, the ones ahead first, so that they don't run into each other.
    let group = 0;
    jobs.forEach((j, i) => { const p = jobs[i - 1]; if (p && (Math.abs(p.was.top - j.was.top) > 4 || Math.abs(p.now.top - j.now.top) > 4)) group++; j.group = group; });
    const down = jobs.length && jobs[0].now.top > jobs[0].was.top;
    if (caret) { const c = caret.getBoundingClientRect(), w = from.words[0]; jobs.push({ el: caret, box: c, now: c, was: from.caret || { left: w.left - 6, top: w.top + w.height * .2, height: w.height * .6 }, group: 0, tall: true }); }
    for (const { el, box, now, was, tall } of jobs) {
      const k = tall || !now.width || !was.width ? was.height / now.height : was.width / now.width, end = was.top + was.height / 2 - k * (now.top + now.height / 2 - box.top);
      el.style.setProperty('--k', k.toFixed(4));
      el.style.setProperty('--dx', (was.left - box.left - k * (now.left - box.left)).toFixed(1) + 'px');
      el.style.setProperty('--dy', (end - box.top).toFixed(1) + 'px');
    }
    // When does each group leave? Tried out on paper: several rhythms, and for each group the moments near its own. In the air the lines spread a little, like a fan, so that others can pass between them. Best is where nobody runs into anybody.
    // Where that is impossible, the smaller group is out of sight just while the other passes. Time is counted in steps of 20 ms.
    const WAY = TRAVEL / STEP, LAST = LATEST / STEP, END = WAY + LAST;
    const boxes = Array.from({ length: group + 1 }, (_, g) => {
      const w = jobs.filter(j => !j.tall && j.group === g), a = f => [Math.min(...w.map(j => f(j).left)), Math.max(...w.map(j => f(j).right)), Math.min(...w.map(j => f(j).top)), Math.max(...w.map(j => f(j).bottom))], was = a(j => j.was), now = a(j => j.now);
      const way = Array.from({ length: WAY + 1 }, (_, i) => { const e = ease(i / WAY), o = was.map((v, k) => v + (now[k] - v) * e), h = (o[3] - o[2]) * .24; return [o[0], o[1] - 1, o[2] + h, o[3] - h]; });
      return { g, n: w.length, way, lone: group > 0 && w.length === 1 && w[0].el.textContent.length < 6 };
    });
    const touch = (p, q) => p[0] < q[1] && q[0] < p[1] && p[2] < q[3] && q[2] < p[3];
    const swell = Array.from({ length: WAY + 1 }, (_, i) => { const x = i / WAY * 2; return ease(x < 1 ? x : 2 - x, .42, .58); });
    const at = (c, i) => { const k = Math.max(0, Math.min(WAY, i - c.wait)), o = c.x.way[k], y = c.fan * swell[k]; return y ? [o[0], o[1], o[2] + y, o[3] + y] : o; };
    const walls = [...document.querySelectorAll('.top, .bar')].map(el => el.getBoundingClientRect()).map(r => [r.left, r.right, r.top, r.bottom]); // the bar on top is there from the beginning
    const unseen = (c, i) => c.long && i > c.first - 2 && i <= c.last;
    function plan(rhythm, order, fan) {
      const done = [];
      for (const x of order) {
        const usual = Math.min(LAST, Math.round((down === rhythm > 0 ? group - x.g : x.g) * Math.abs(rhythm))); let best = null;
        if (x.lone) { done.push({ x, wait: usual, fan: 0, first: 1, last: usual + WAY - 1, long: WAY }); continue; } // one short word alone in the air looks lost: it goes out where it was and comes up where it belongs
        for (let d = 0; d <= LAST && !(best && !best.long); d++) for (const wait of d ? [usual + d, usual - d] : [usual]) {
          if (wait < 0 || wait > LAST) continue;
          const me = { x, wait, fan: Math.round((x.g - group / 2) * fan) }; let first = 0, last = 0;
          for (let i = 1; i < END; i++) { const p = at(me, i); if (walls.some(w => touch(p, w)) || done.some(c => !unseen(c, i) && touch(p, at(c, i)))) { first ||= i; last = i; } }
          const long = first ? last - first + 1 : 0;
          if (!best || long < best.long) best = { ...me, first, last, long };
          if (!long) break;
        }
        done.push(best);
      }
      // many words out of sight at once are worse than a few for longer
      let cost = 0; for (let i = 1; i <= END; i++) cost += done.reduce((n, c) => n + (!c.x.lone && unseen(c, i) ? c.x.n : 0), 0) ** 2;
      return { done, cost };
    }
    const first = (x, y) => (y.g === 0) - (x.g === 0), orders = [boxes.slice().sort((x, y) => first(x, y) || y.n - x.n), boxes.slice().sort((x, y) => first(x, y) || (down ? y.g - x.g : x.g - y.g)), boxes.slice()];
    let chosen = null;
    const begun = performance.now();
    for (const fan of [0, 8, 14, 20, 28]) for (const ms of [200, 280, 120, 60, 0]) for (const order of orders) {
      if (chosen && (!chosen.cost || performance.now() - begun > 30)) break;
      const p = plan(group ? ms / group / STEP : 0, order, fan); if (!chosen || p.cost < chosen.cost) chosen = p;
    }
    const plans = chosen.done.sort((a, b) => a.x.g - b.x.g);
    for (const j of jobs) {
      const c = plans[j.group], s = j.el.style;
      s.setProperty('--wait', c.wait * STEP + 'ms'); s.setProperty('--fan', c.fan + 'px');
      if (j.tall) continue;
      j.el.classList.toggle('is-passing', !!c.long);
      if (c.long) { s.setProperty('--out', Math.max(0, c.first * STEP - 110) + 'ms'); s.setProperty('--in', (c.last + (c.x.lone ? 1 : 3)) * STEP + 'ms'); }
    }
    // The text around comes up from 200 ms. What the words still have to pass waits until they are through.
    let last = 0;
    const around = [...document.querySelectorAll(AROUND)].filter(el => !el.contains(target) && !target.contains(el)).map(el => ({ el, rects: [...el.getClientRects()].filter(r => r.width && r.bottom > 0 && r.top < innerHeight).map(r => [r.left, r.right, r.top, r.bottom]) })).filter(x => x.rects.length);
    for (const { el, rects } of around) {
      let clear = 0;
      for (const c of plans) for (let i = 10; i <= END; i++) if (!unseen(c, i) && rects.some(r => touch(at(c, i), r))) clear = Math.max(clear, (i + 1) * STEP);
      el.classList.toggle('is-crossed', clear > 200);
      if (clear > 200) { el.style.setProperty('--clear', clear + 'ms'); last = Math.max(last, clear + 220); }
    }
    finish('is-arriving', Math.max(TRAVEL + LATEST + 240, last + 30));
    return true;
  }

  new MutationObserver(list => {
    let screen = null, target = null;
    for (const m of list) for (const n of m.addedNodes) {
      if (n.nodeType !== 1) continue;
      screen = screen || (n.matches('[data-screen]') ? n : n.querySelector('[data-screen]'));
      target = target || (n.matches('[data-arrive]') ? n : n.querySelector('[data-arrive]'));
    }
    if (target && target.isConnected && arrive(target)) return;
    if (screen && !calm.matches) { root.classList.remove('is-arriving'); root.classList.add('is-entering'); finish('is-entering', 320); }
  }).observe(root, { childList: true, subtree: true });
})();
