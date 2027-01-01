import { fileURLToPath } from "node:url"
import tailwind from "@tailwindcss/vite"
import { defineConfig } from "vite"

const at = (p: string) => fileURLToPath(new URL(p, import.meta.url))

// Three pages of plain HTML, one sheet, and the front page's one script (src/stage.js, with motion in it). What is in
// public/ (count.js, flag.js, the pictures, the fonts) goes out as it is.
export default defineConfig({
  plugins: [tailwind()],
  build: { modulePreload: { polyfill: false }, rollupOptions: { input: [at("index.html"), at("support.html"), at("privacy.html")] } },
})
