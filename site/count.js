// Counts what is opened and which download is pressed, in our PostHog project (EU). Nothing is kept on the visitor's
// device: the id is made anew each time a page opens and is gone with it. No location, no address's query but the
// campaign's, and of where one came from only the host. Silent off the real site, and for who asks not to be tracked.
const KEY = "phc_pjcwL6LTpEnXw4sZq6ixn78fAA9tRgcpmtY7o3qE7JxP"
const id = "final-site-" + Array.from(crypto.getRandomValues(new Uint8Array(12)), (b) => b.toString(16).padStart(2, "0")).join("")
const quiet = location.hostname !== "final.marrowkit.com" || navigator.globalPrivacyControl || navigator.doNotTrack === "1"

function from() {
  try { return new URL(document.referrer).hostname } catch { return "$direct" }
}

function count(event, more) {
  if (quiet) return
  const campaign = Object.fromEntries([...new URLSearchParams(location.search)].filter(([k]) => /^utm_(source|medium|campaign)$/.test(k)).map(([k, v]) => [k, v.slice(0, 80)]))
  const properties = { $current_url: location.origin + location.pathname, $host: location.hostname, $pathname: location.pathname, $referring_domain: from(), $process_person_profile: false, $geoip_disable: true, ...campaign, ...more }
  fetch("https://eu.i.posthog.com/i/v0/e/", { method: "POST", keepalive: true, credentials: "omit", referrerPolicy: "no-referrer", body: JSON.stringify({ api_key: KEY, event, distinct_id: id, properties }) }).catch(() => {})
}

count("$pageview")
addEventListener("click", (e) => {
  const to = e.target.closest?.("a")?.hostname
  if (to === "dl.marrowkit.com") count("site_download", { what: "mac" })
  else if (to === "apps.apple.com") count("site_download", { what: "ios" })
})
