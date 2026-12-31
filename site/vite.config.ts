import { fileURLToPath } from "node:url"
import tailwind from "@tailwindcss/vite"
import { defineConfig } from "vite"

const at = (p: string) => fileURLToPath(new URL(p, import.meta.url))

// Three pages of plain HTML and one sheet. What is in public/ (count.js, flag.js, the pictures, the fonts) goes out as it is.
export default defineConfig({
  plugins: [tailwind()],
  build: { rollupOptions: { input: [at("index.html"), at("support.html"), at("privacy.html")] } },
})
