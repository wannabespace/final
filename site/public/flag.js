// The flag behind the window waves as the page opens, then rests on the frame that flag.png holds.
// Nothing else on the site needs a script: without this one, or under Reduce Motion, flag.png is there alone.
const CELL = 4, W = 720, H = 300, SQUARE = 26, REST = 40, LASTS = 14000
const BAYER = [0, 32, 8, 40, 2, 34, 10, 42, 48, 16, 56, 24, 50, 18, 58, 26, 12, 44, 4, 36, 14, 46, 6, 38, 60, 28, 52, 20, 62, 30, 54, 22,
  3, 35, 11, 43, 1, 33, 9, 41, 51, 19, 59, 27, 49, 17, 57, 25, 15, 47, 7, 39, 13, 45, 5, 37, 63, 31, 55, 23, 61, 29, 53, 21]
const ramp = (v) => Math.min(1, Math.max(0, v))

// One frame at `t`, a pixel a cell: chequers bent by two waves, lit by their slope, dithered to one ink.
// It flies from the right: its top half thins out toward the headline, its lower half goes all the way.
function flag(ctx, t, [r, g, b]) {
  const image = ctx.createImageData(W, H), px = new Uint32Array(image.data.buffer)
  const ink = (255 << 24) | (b << 16) | (g << 8) | r
  for (let x = 0; x < W; x++) {
    const a = x * 0.031 - t, c = x * 0.067 - t * 1.7
    const lift = 9 * Math.sin(a) + 3.5 * Math.sin(c), light = 0.5 - 0.5 * Math.cos(a + 0.6)
    const column = Math.floor((x + 5 * Math.sin(a + 1.2)) / SQUARE), right = ramp((x - W + 146) / 56)
    for (let y = 0; y < H; y++) {
      const v = y + lift, dark = (column + Math.floor(v / SQUARE)) & 1
      const top = Math.max(right * ramp((v - 8) / 30), ramp((v - 112) / 34) * ramp(x / 40))
      const level = top * ramp((H - 14 - v) / 60) * (dark ? 0.5 + 0.5 * light : 0.02 + 0.2 * light)
      if (level * 64 > BAYER[(y & 7) * 8 + (x & 7)]) px[y * W + x] = ink
    }
  }
  ctx.putImageData(image, 0, 0)
}

const box = document.querySelector(".hero .flag")
if (box?.clientWidth && !matchMedia("(prefers-reduced-motion: reduce)").matches) {
  const canvas = document.createElement("canvas"), ctx = canvas.getContext("2d")
  const ink = getComputedStyle(box).backgroundColor.match(/\d+/g).map(Number)
  canvas.width = W
  canvas.height = H
  let from = 0, last = -1
  const step = (now) => {
    from ||= now
    const p = Math.min(1, (now - from) / LASTS), k = Math.floor((now - from) / 50)
    if (p === 1) return box.classList.remove("waving"), canvas.remove()
    if (k !== last) flag(ctx, REST - 7 * (1 - p) ** 1.6, ink), last = k
    if (!canvas.isConnected) box.append(canvas), box.classList.add("waving")
    requestAnimationFrame(step)
  }
  requestAnimationFrame(step)
}
