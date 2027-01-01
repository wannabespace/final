// The stage's story, played over the still moment index.html holds: a task is sent to Miso, its subagents come and work,
// one of them on mini, one asks, the phone answers, they end and Miso says so. Then it rests and begins again.
// Everything here changes opacity or transform alone, on one clock (a sequence of motion's, run by the browser's own
// animations), so nothing is laid out again. It moves as the app does: what comes fades in over 200 ms where it stands,
// what goes is gone at once, a word or a mark that changes does so in one step, and a reply comes as a whole block.
// Without this script, or under Reduce Motion, the still moment stands alone.
import { animateSequence } from "motion/mini"

const scene = document.querySelector(".scene"), hold = document.querySelector(".hold")
const calm = matchMedia("(prefers-reduced-motion: reduce)")
const FADE = 0.2, ONCE = 0.01, ROOM = [0.22, 1, 0.36, 1]
// The moment the page is written at: the play starts from it, so nothing jumps as the script takes over.
const STILL = 6.4

function story() {
  const parts = [...scene.querySelectorAll("[data-a]")], names = [...new Set(parts.map((e) => e.dataset.a))]
  const of = (name) => parts.filter((e) => e.dataset.a === name)
  // What is there as the story begins; the rest comes. `now` follows the story as it is written down.
  const first = new Set("st:idle ph send:off mn:live rows live field r1t:a r1m:spin r2t:a r2m:spin r3t:a r3m:spin r3n:a k3m:spin".split(" "))
  const now = new Map(names.map((n) => [n, first.has(n)])), seq = []
  const set = (at, name, to, duration = to ? FADE : ONCE) => {
    if (now.get(name) === to) return
    now.set(name, to)
    seq.push([of(name), { opacity: to ? [0, 1] : [1, 0] }, { at, duration, ease: "linear" }])
  }
  const on = (at, ...all) => all.forEach((n) => set(at, n, true))
  const off = (at, ...all) => all.forEach((n) => set(at, n, false))
  // One of several in one place ("st:idle", "st:working"): in one step.
  const one = (at, ...all) => all.forEach((pick) => {
    const group = pick.split(":")[0] + ":"
    for (const n of names) if (n.startsWith(group)) set(at, n, n === pick, ONCE)
  })
  const move = (at, name, from, to, duration, ease = ROOM) => seq.push([of(name), { transform: [from, to] }, { at, duration, ease }])
  const up = "translateY(0px)"
  // The chats under Miso's subagents stand higher by a row for each that is not there: at once, as the app's list does.
  const rows = (at, was, is) => move(at, "chats", `translateY(${(was - 3) * 48}px)`, `translateY(${(is - 3) * 48}px)`, ONCE, "linear")

  // 1. The task, written and sent.
  off(0.7, "ph"), set(0.7, "typed", true, ONCE), one(0.7, "send:on")
  move(1.6, "send:on", up, "translateY(1px)", 0.08, "linear")
  off(1.7, "typed"), set(1.7, "ph", true, ONCE), one(1.7, "send:off", "st:working", "mm:spin", "hw:0"), on(1.7, "told")
  move(1.7, "send:on", "translateY(1px)", up, ONCE, "linear")
  // 2. Miso starts three subagents, each on another maker's model.
  on(2.7, "blk", "r1", "k1"), one(2.7, "n:1", "sum:w1", "hw:1"), rows(2.7, 0, 1)
  on(3.1, "r2", "k2"), one(3.1, "n:2", "sum:w2", "hw:2"), rows(3.1, 1, 2)
  on(3.5, "r3", "k3"), one(3.5, "n:3", "sum:w3", "hw:3", "st:wait3"), rows(3.5, 2, 3)
  // The second works on mini: the way there, then its command and what it prints.
  for (const lap of [3.4, 3.9]) for (let i = 1; i <= 6; i++) set(lap + i * 0.06, "p" + i, true, ONCE), set(lap + i * 0.06 + 0.18, "p" + i, false)
  on(4.5, "cmd"), one(4.5, "mn:spin")
  on(5.1, "out1")
  // 3. The third asks. The question is in the window and on the phone.
  one(5.7, "r3n:q", "r3t:q", "r3m:dot", "k3m:dot", "sum:ask", "hw:ask", "st:needs", "mm:dot"), set(5.7, "r3hi", true, ONCE)
  on(5.8, "ask")
  // It is pressed on the phone, and the window has the answer with it.
  set(7.9, "touch", true, 0.14)
  move(8.25, "touch", "scale(1)", "scale(0.86)", 0.08, "linear")
  set(8.25, "pressed", true, ONCE)
  off(8.5, "pressed", "live", "field"), set(8.5, "touch", false, 0.16), set(8.5, "set", true, ONCE), set(8.5, "you", true, ONCE)
  move(8.7, "touch", "scale(0.86)", "scale(1)", ONCE, "linear")
  one(9.0, "r3n:c", "r3t:c", "r3m:spin", "k3m:spin", "sum:w3", "hw:3", "st:wait3", "mm:spin"), off(9.0, "r3hi")
  // 4. They end one by one.
  one(10.3, "r3m:dot", "r3t:b", "sum:d1", "hw:2", "st:wait2"), off(10.3, "k3"), rows(10.3, 3, 2)
  on(10.9, "out2"), one(10.9, "mn:live")
  one(11.0, "r2m:dot", "r2t:b", "sum:d2", "hw:1", "st:wait1"), off(11.0, "k2"), rows(11.0, 2, 1)
  one(11.8, "r1m:dot", "r1t:b", "sum:d3", "hw:0", "st:working"), off(11.8, "k1"), rows(11.8, 1, 0)
  // Their rows fold to the one line, and Miso says it is ready.
  off(12.5, "rows"), on(12.6, "bell")
  move(12.5, "below", up, "translateY(-136px)", 0.22), move(12.5, "pbelow", up, "translateY(-88px)", 0.22)
  on(13.3, "reply"), one(13.3, "st:idle"), off(13.3, "mm:spin", "hw:0")
  // Rest, then all of it goes softly and what was changed under it is put back unseen.
  const end = 19.3, seen = new Set("told blk ask bell reply cmd out1 out2".split(" "))
  for (const n of seen) set(end, n, false, 0.4)
  for (const n of names) set(end + 0.45, n, first.has(n), ONCE)
  move(end + 0.45, "below", "translateY(-136px)", up, ONCE), move(end + 0.45, "pbelow", "translateY(-88px)", up, ONCE)
  seq.push([scene, { opacity: [1, 1] }, { at: 0, duration: end + 0.9 }])
  return seq
}

let play, asked = true, seen = true
// It goes on only where it is seen and wanted: on screen, in a tab in front, not held by the button.
function follow() {
  if (!play) return
  const go = asked && seen && !document.hidden
  go ? play.play() : play.pause()
  scene.classList.toggle("held", !go)
}
function start() {
  if (calm.matches) {
    play?.cancel(), play = undefined
    scene.classList.remove("live", "held")
    return hold.hidden = true
  }
  if (play) return
  play = animateSequence(story(), { repeat: Infinity })
  play.time = STILL
  scene.classList.add("live")
  hold.hidden = false
  follow()
}

if (scene && hold) {
  hold.addEventListener("click", () => {
    asked = !asked
    hold.toggleAttribute("data-held", !asked)
    hold.setAttribute("aria-label", asked ? "Pause the animation" : "Play the animation")
    follow()
  })
  new IntersectionObserver(([e]) => (seen = e.isIntersecting, follow()), { threshold: 0.15 }).observe(scene)
  document.addEventListener("visibilitychange", follow)
  calm.addEventListener("change", start)
  start()
}
