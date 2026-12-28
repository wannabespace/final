// Final updating itself, from end to end, on this Mac and with nothing of its person's:
//
//   blood build && node release/update_proof.mjs [<the executable, ./final if none is named>]
//
// A stand-in Final.app (that executable, with a made up id) in a scratch folder, with a scratch HOME, asks a feed on
// 127.0.0.1. Its maker is a stand-in too: a certificate made here, in a keychain made here, named to codesign by its
// path and never put in the search list. What the update package holds by itself (proof/update.ts of MarrowKit) is not
// proved again; this holds what Final makes of it: what is said, what a press does, the server, the chats.
import { spawn, spawnSync } from "node:child_process"
import { createHash } from "node:crypto"
import { chmodSync, cpSync, existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, realpathSync, renameSync, rmSync, statSync, writeFileSync } from "node:fs"
import { createServer } from "node:http"
import { tmpdir } from "node:os"
import { join, resolve } from "node:path"
import { fileURLToPath } from "node:url"

const root = fileURLToPath(new URL("..", import.meta.url))
const program = resolve(process.argv[2] ?? join(root, "final"))
const tmp = realpathSync(mkdtempSync(join(tmpdir(), "fp-")))
const ID = "com.example.final-proof"
const sleep = (ms) => new Promise((r) => setTimeout(r, ms))
const ran = (words, env = process.env) => { const r = spawnSync(words[0], words.slice(1), { cwd: tmp, env, encoding: "utf8", maxBuffer: 1 << 28 }); return { code: r.status ?? 128, out: (r.stdout ?? "") + (r.stderr ?? "") } }
const run = (words) => { const r = ran(words); if (r.code !== 0) throw new Error(words.join(" ") + "\n" + r.out); return r.out }
const read = (f) => { try { return readFileSync(f, "utf8") } catch { return "" } }

const pids = () => ran(["pgrep", "-f", tmp + "/"]).out.trim().split("\n").filter((p) => p && Number(p) !== process.pid)
const keychain = join(tmp, "proof.keychain-db")
const register = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
let ended = false
function end() {
  if (ended) return
  ended = true
  for (const p of pids()) ran(["kill", "-9", p])
  ran(["security", "delete-keychain", keychain])
  // macOS notes an application that ran by itself.
  for (const p of new Set([...ran([register, "-dump"]).out.matchAll(/^path: +(.*) \(0x[0-9a-f]+\)$/gm)].map((m) => m[1]))) if (p.startsWith(tmp + "/")) ran([register, "-u", p])
  if (process.env.KEEP) console.log("kept: " + tmp); else rmSync(tmp, { recursive: true, force: true })
}
process.on("exit", end)
for (const s of ["SIGINT", "SIGTERM", "SIGHUP"]) process.on(s, () => process.exit(1))
process.on("uncaughtException", (e) => { console.error(e); process.exit(1) })

let held = 0
function holds(what, ok, said = "") {
  if (!ok) { console.error("proof: does not hold: " + what + "\n" + String(said)); process.exit(1) }
  held++
  console.log("  " + what)
}

// ---- The makers

const lists = run(["security", "list-keychains"])
run(["security", "create-keychain", "-p", "proof", keychain])
run(["security", "unlock-keychain", "-p", "proof", keychain])
for (const who of ["Maker", "Other"]) {
  writeFileSync(join(tmp, "cnf"), "[req]\ndistinguished_name=dn\nx509_extensions=ext\nprompt=no\n[dn]\nCN=Stand-in " + who + "\n[ext]\nbasicConstraints=critical,CA:false\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=critical,codeSigning\n")
  run(["/usr/bin/openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "2", "-keyout", "key", "-out", "crt", "-config", "cnf"])
  run(["/usr/bin/openssl", "pkcs12", "-export", "-inkey", "key", "-in", "crt", "-out", "p12", "-passout", "pass:x"])
  run(["security", "import", "p12", "-P", "x", "-f", "pkcs12", "-k", keychain, "-T", "/usr/bin/codesign"])
}
for (const f of ["key", "crt", "p12", "cnf"]) rmSync(join(tmp, f))
run(["security", "set-key-partition-list", "-S", "apple-tool:,apple:", "-k", "proof", keychain])

// ---- The feed

const served = {}
let asks = []
const server = createServer((req, res) => {
  asks.push({ method: req.method, at: req.url, headers: Object.keys(req.headers).sort().join(" "), agent: req.headers["user-agent"] })
  const body = served[req.url.split("/").pop()]
  if (!body) { res.writeHead(404).end(); return }
  const from = Number(/^bytes=(\d+)-$/.exec(req.headers.range ?? "")?.[1] ?? 0)
  if (from >= body.length) { res.writeHead(416).end(); return }
  res.writeHead(from ? 206 : 200, { "content-length": body.length - from, ...(from ? { "content-range": "bytes " + from + "-" + (body.length - 1) + "/" + body.length } : {}) }).end(body.subarray(from))
})
await new Promise((r) => server.listen(0, "127.0.0.1", r))
const base = "http://127.0.0.1:" + server.address().port + "/d/wannabespace/final/"

// ---- The releases

const sum = (b) => createHash("sha256").update(b).digest("hex")
const sign = (path, who, id) => run(["codesign", "--force", "--options", "runtime", "--timestamp=none", "--keychain", keychain, "--sign", who === "ad hoc" ? "-" : "Stand-in " + who, "--identifier", id, path])
writeFileSync(join(tmp, "falls.c"), "int main(void) { return 3; }\n")
run(["clang", "-mmacosx-version-min=15.0", "-arch", "arm64", "-o", "falls", "falls.c"])
let made = 0
/** An application of a build; falls: one that ends as it starts. Each is made a second or more after the one before, as real ones are, since a server is replaced by a window built after it. */
async function build(number, version, { who = "Maker", falls = false } = {}) {
  await sleep(1100)
  const app = join(tmp, "b" + ++made, "Final.app"), inside = join(app, "Contents")
  mkdirSync(join(inside, "MacOS"), { recursive: true })
  mkdirSync(join(inside, "Resources/assets"), { recursive: true })
  cpSync(falls ? join(tmp, "falls") : program, join(inside, "MacOS/final"))
  cpSync(join(root, "assets/fonts"), join(inside, "Resources/assets/fonts"), { recursive: true })
  const keys = { CFBundleIdentifier: ID, CFBundleName: "Final", CFBundleExecutable: "final", CFBundlePackageType: "APPL", CFBundleInfoDictionaryVersion: "6.0", CFBundleShortVersionString: version, CFBundleVersion: String(number), LSMinimumSystemVersion: "15.0", MarrowUpdates: base, MarrowChannel: "latest" }
  writeFileSync(join(inside, "Info.plist"), JSON.stringify(keys))
  run(["plutil", "-convert", "xml1", join(inside, "Info.plist")])
  sign(app, who, ID)
  return { number, version, app }
}
const FEED = "latest-mac-arm64.json"
let minute = 0
/** Serves a build, as marrow's feed does. */
function serve(b, { who = "Maker", over = {} } = {}) {
  const zip = "Final-" + b.version + "-" + b.number + ".zip"
  if (!served[zip]) { run(["ditto", "-c", "-k", "--keepParent", b.app, zip]); served[zip] = readFileSync(join(tmp, zip)) }
  const date = new Date(Date.now() + ++minute * 60000).toISOString().slice(0, 19) + "Z"
  const text = JSON.stringify({ feed: 1, id: ID, channel: "latest", version: b.version, build: String(b.number), date, os: "mac", arch: "arm64", min_os: "15.0", rollout: 100, withdrawn: [], notes: "", files: [{ url: base + zip, size: served[zip].length, sha256: sum(served[zip]) }], ...over })
  const f = join(tmp, "feed")
  writeFileSync(f, text)
  rmSync(f + ".sig", { force: true })
  run(["codesign", "--force", "--timestamp=none", "--keychain", keychain, "--sign", "Stand-in " + who, "--identifier", ID + ".feed." + sum(readFileSync(f)), "--detached", f + ".sig", f])
  served[FEED] = readFileSync(f)
  served[FEED + ".sig"] = readFileSync(f + ".sig")
  return zip
}

// ---- A person's Mac: a stand-in Claude Code answers there, once the file "hold" is gone

const CLAUDE = `#!/bin/sh
H=$(cd "$(dirname "$0")/../.." && pwd)
say() { printf '%s\\n' "$1"; }
while IFS= read -r line; do
  case $line in
  *'"initialize"'*) say '{"type":"control_response","response":{"subtype":"success","request_id":"init","response":{"models":[{"value":"haiku","resolvedModel":"claude-haiku-4-5","description":"Haiku 4.5 · Stub"}]}}}' ;;
  *'"type":"user"'*)
    say '{"type":"system","subtype":"init","model":"claude-haiku-4-5","session_id":"proof"}'
    while [ -e "$H/hold" ]; do sleep 0.2; done
    say '{"type":"assistant","message":{"role":"assistant","content":[{"type":"text","text":"The reply that outlived the window."}],"usage":{"input_tokens":10,"output_tokens":5}}}'
    say '{"type":"result","subtype":"success","is_error":false,"duration_ms":10,"total_cost_usd":0.001}' ;;
  esac
done
`
let macs = 0
function mac(b) {
  const dir = join(tmp, String(++macs)), home = join(dir, "h"), app = join(dir, "Final.app")
  mkdirSync(join(home, ".local/bin"), { recursive: true })
  mkdirSync(join(home, "Library/Application Support"), { recursive: true })
  mkdirSync(join(home, "proj"))
  for (const c of ["codex", "agy", "grok", "gemini"]) writeFileSync(join(home, ".local/bin", c), "#!/bin/sh\nexit 1\n")
  writeFileSync(join(home, ".local/bin/claude"), CLAUDE)
  for (const c of readdirSync(join(home, ".local/bin"))) chmodSync(join(home, ".local/bin", c), 0o755)
  run(["cp", "-Rc", b.app, app])
  asks = []
  const env = { HOME: home, USER: "proof", SHELL: "/bin/sh", LANG: "en_US.UTF-8", TMPDIR: tmp, PATH: join(home, ".local/bin") + ":/usr/bin:/bin:/usr/sbin:/sbin", FINAL_DEBUG: "1", FINAL_HIDE: "1", FINAL_OPEN: "none", FINAL_COPY: "none", FINAL_TERMINAL: "none", FINAL_TRASH: "", FINAL_CHAT: "", FINAL_FACTS_URL: "" }
  return { dir, home, app, env, final: join(app, "Contents/MacOS/final"), up: join(home, "Library/Application Support", ID, "update") }
}
const open = (m) => { const k = spawn(m.final, [join(m.home, "proj")], { env: m.env, stdio: "ignore", cwd: m.home }); k.on("error", () => {}); return k }
const log = (m) => read(join(m.home, ".final/updates"))
const last = (m) => log(m).split("\n").filter(Boolean).at(-1) ?? ""
// A window no one sees draws only on an event: something is always said to it.
const inject = async (m, ...lines) => {
  const f = join(m.home, ".final/inject")
  for (let i = 0; existsSync(f) && i < 200; i++) await sleep(20)
  writeFileSync(f + ".new", lines.join("\n") + "\n")
  renameSync(f + ".new", f)
}
async function until(what, ok, m, seconds = 90) {
  const at = Date.now()
  while (Date.now() - at < seconds * 1000) {
    if (ok()) { holds(what, true); return }
    if (!existsSync(join(m.home, ".final/inject")) && existsSync(join(m.home, ".final"))) await inject(m, "hold off")
    await sleep(100)
  }
  holds(what, false, log(m) + "\nin update: " + (existsSync(m.up) ? readdirSync(m.up) : "none") + "\nasked: " + JSON.stringify(asks.slice(-8)) + "\n" + read(join(m.home, ".final/server.log")))
}
const windows = (m) => ran(["pgrep", "-f", "^" + m.final + "( " + m.home + "/proj)?$"]).out.trim().split("\n").filter(Boolean)
const servers = (m) => ran(["pgrep", "-f", "^" + m.final + " --serve"]).out.trim().split("\n").filter(Boolean)
const buildOf = (m) => run(["plutil", "-extract", "CFBundleVersion", "raw", join(m.app, "Contents/Info.plist")]).trim()
const chat = (m, ...words) => ran([m.final, "read", ...words], m.env).out
async function gone(m) { for (const p of [...windows(m), ...servers(m)]) ran(["kill", p]); await until("it closes", () => ran(["pgrep", "-f", m.dir + "/"]).out.trim() === "", m) }

const one = await build(1, "0.1.0")
const two = await build(2, "0.1.1")
const fallen = await build(3, "0.1.2", { falls: true })
const four = await build(4, "0.1.3")

console.log("From 0.1.0 to 0.1.1, with a chat at work")
{
  serve(two)
  const m = mac(one)
  writeFileSync(join(m.home, "hold"), "")
  open(m)
  await until("the foot says it, with nobody asking", () => last(m).includes("Final 0.1.1 is ready · Restart"), m)
  holds("until then nothing was said of it", !/Checking|Downloading|Failed|Refused/.test(log(m)), log(m))
  holds("the app is as it was", buildOf(m) === "1")
  holds("only plain GETs of the feed, its signature and the zip were sent", asks.length > 0 && asks.every((a) => a.method === "GET" && /^\/d\/wannabespace\/final\/(latest-mac-arm64\.json(\.sig)?|Final-0\.1\.1-2\.zip)$/.test(a.at)), JSON.stringify(asks))
  holds("with curl's own headers and nothing else", asks.every((a) => /^accept host( range)? user-agent$/.test(a.headers) && /^curl\/[\d.]+$/.test(a.agent)), JSON.stringify(asks))
  // A chat from a shell, so that no window asks macOS for banners.
  const said = join(m.dir, "chat")
  spawn("/bin/sh", ["-c", '"$0" chat --in "$1" "Stay at work" > "$2" 2>&1', m.final, join(m.home, "proj"), said], { env: m.env, stdio: "ignore" })
  await until("a chat works", () => /chat \S+ \(/.test(read(said)) && servers(m).length === 1, m)
  const id = /chat (\S+) \(/.exec(read(said))[1]
  await sleep(1500)
  await inject(m, "new", "draft Words not sent yet")
  await sleep(2500)
  const before = { window: windows(m)[0], server: servers(m)[0] }
  await inject(m, "updatenow")
  await until("a press then only says that it works", () => last(m).includes("1 chat is working: it goes on in Final's server"), m)
  holds("and takes nothing", windows(m)[0] === before.window && buildOf(m) === "1")
  await inject(m, "updatenow")
  await until("Restart there brings the new version", () => last(m).startsWith("0.1.1\t"), m)
  holds("in the old one's place", buildOf(m) === "2" && !windows(m).includes(before.window))
  holds("the chat's turn goes on in the server there was", servers(m).join() === before.server, servers(m).join())
  await until("well started, nothing of the old one is left", () => existsSync(m.up) && !readdirSync(m.up).some((f) => ["new", "trial", "journal", "well"].includes(f)), m)
  await sleep(2000)
  holds("still the same server while the turn runs", servers(m).join() === before.server)
  rmSync(join(m.home, "hold"))
  await until("once no turn runs the server is the new version's", () => servers(m).length === 1 && servers(m)[0] !== before.server, m)
  holds("the chat is there with its reply", chat(m, id).includes("The reply that outlived the window."), chat(m, id))
  holds("and so are the words not sent", read(join(m.home, ".final/drafts")).includes("Words not sent yet"))
  await inject(m, "updates")
  await until("asked, it is the newest", () => last(m).includes("Final 0.1.1 is the newest version."), m)
  await gone(m)
}

console.log("A version that does not start")
{
  serve(fallen)
  const m = mac(one)
  open(m)
  await until("it is ready like any", () => last(m).includes("Final 0.1.2 is ready"), m)
  await inject(m, "updatenow")
  await until("the version before is back, and says so", () => last(m).startsWith("0.1.0\t") && last(m).includes("Final 0.1.2 did not start"), m)
  holds("it is the build it was", buildOf(m) === "1")
  await inject(m, "updates")
  await until("it is not tried again", () => last(m).includes("is not tried again"), m)
  serve(four)
  await inject(m, "updates")
  await until("the next one is", () => last(m).includes("Final 0.1.3 is ready"), m)
  await inject(m, "updatelater")
  await until("dismissed, the foot is quiet", () => last(m).split("\t")[3] === "", m)
  await gone(m)
}

console.log("What is not the maker's")
for (const [what, says, spoil] of [
  ["a feed changed on the way", "not signed by this app's maker", () => { serve(two); served[FEED] = Buffer.from(String(served[FEED]).replace('"rollout":100', '"rollout":99')) }],
  ["a feed another signed", "not signed by this app's maker", () => serve(two, { who: "Other" })],
  ["an archive changed on the way", "", () => { const zip = serve(two); const b = Buffer.from(served[zip]); b[b.length >> 1] ^= 1; served[zip] = b }],
]) {
  const kept = { ...served }
  const m = mac(one)
  spoil()
  open(m)
  await until("it opens", () => last(m) !== "", m)
  await inject(m, "updates")
  await until(what + " is refused, in plain words", () => /State\.(Refused|Failed)/.test(last(m)) && last(m).includes(says), m)
  holds("nothing is ready and the app is as it was", !log(m).includes("State.Ready") && buildOf(m) === "1", log(m))
  await gone(m)
  for (const k of Object.keys(served)) delete served[k]
  Object.assign(served, kept)
}
{
  serve(two)
  const m = mac(await build(1, "0.1.0", { who: "ad hoc" }))
  open(m)
  await until("a copy signed ad hoc opens", () => last(m) !== "", m)
  await sleep(4000)
  await inject(m, "updates")
  await until("and says why it does not update itself", () => last(m).includes("signed for the Mac that made it"), m)
  holds("having asked the network nothing", asks.length === 0, JSON.stringify(asks))
  await gone(m)
}
holds("the keychain search list is as it was", run(["security", "list-keychains"]) === lists)
server.closeAllConnections()
server.close()
console.log("proof: Final updates itself: " + held + " facts hold")
process.exit(0)
