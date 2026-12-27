# Direction B: routes and pages (`route`, `snap`)

The design for the implementer of direction B of docs/toolkit/PLAN.md. Everything here was
compiled, tested and linted on Blood 0.0.24 in a scratch workspace of two packages (`route`, and
`snap` depending on it, on `ui` and on `html`): `blood check` ok, `blood test` 77 tests passed
(two of them seeded, eight cases each), `blood lint` 0 findings. The code in sections 3 and 6 is that
code, whole: copy it, do not redesign it. Where this document and PLAN.md differ (section 1), this
document wins for `route` and `snap`.

Contents: 1 what differs from PLAN.md; 2 route, the API and what was settled; 3 route, the code;
4 route in Final (F1); 5 snap, the API, its honest form and its limits; 6 snap, the code; 7 the
tests, numbered; 8 traps of the compiler; 9 what is left out; 10 the READMEs; 11 tasks, in order;
12 what the other directions must know; 13 what remains uncertain.

## 1. What differs from PLAN.md

route (PLAN 2.2, appendix B):

1. `Route.parse` takes a `route.Location` (path, search params, hash), not a raw `str`. Search
   params are part of a route for a TanStack Router user, and a route that reads them from a raw
   string would parse the address a second time. `route.resolve<R>(href)` is the one-call form.
2. `Pattern.new(text) -> Option<Pattern>` replaces an infallible parse: a pattern with a duplicate
   name, a rest that is not last, an empty name or a dot segment is a bug at the call site, and
   says so. `Pattern.fill` returns `Option<str>` (a missing or empty parameter fills nothing).
3. New: `Search`, `Location`, `href`, `segments`, `joined`, `resolve`, `round_trips`,
   `pick`, `Pattern.beats`, `Match`. `Params` and `Search` keep their lists private.
4. A guard is `(from: R, to: R) -> Guard<R>` with `Guard { Pass, Redirect { to }, Refuse }`, not
   `Option<R>`: refusing and redirecting are different answers. `History.go` returns `Went { Moved,
   Redirected, Same, Refused }`. A redirect's target is guarded again, at most `REDIRECTS_MAX` (8)
   times, then refused.
5. New on `History`: `bounded`, `len`, `can_forward`, `trail`, `back_to`, `reset`, `admit`,
   `open`, `hold`, `held`, `land`. Home (the route it was made with) is pinned: the bound
   (`HISTORY_CAP`, 128) drops the oldest route after home, and `reset` goes home.
6. No plain stack beside `History` for F1: the panels fit `History<Panel>` with a `Panel.None`
   home (section 4, proved by test 14).

snap (PLAN 2.7, appendix C):

7. `snap.page(scene, options: snap.Options)` replaces `page(scene, title)`: a page needs a
   language, a theme, fonts, and the addresses and shapes a frame does not hold.
8. New: `fragment` (a piece for a page of your own, and for a server's answer), `page_pair`
   (dark and light in one document), `audit` (what the page cannot show, as lines; the gallery's
   gate), `still` (the headless scene in one call), `mono_text` and `MONO` (text that fits),
   `file_of` (the one function that turns an address into a file).
9. `snap.site` takes `routes: [R]`, fails `Unplaced { path }` as well as `std.sys.IoError`,
   checks every address before writing anything, and writes `<dir>/<path>/index.html`.
10. The page is not a list of boxes and text in tree order (appendix C): it is read from the
    frame's paint buffers, in the GPU's own order, so strokes, borders, icons, images, clips,
    opacity and overlays are all there. PLAN's "unproven" list is answered in section 5.4.

## 2. route: the API and what was settled

`route` depends on `std` only. No `ui`, no `flow`, no `html`: a server, a terminal client and a
window use the same routes. Its namespace is `route`; its files are flat in `pkg/route`.

### 2.1 The shape, for someone who knows TanStack Router

| TanStack Router | route |
| --- | --- |
| route tree, typed routes | your own `enum`, a variant a route; `impl route.Route` gives it an address |
| path params `$id` | `:id` in a `Pattern`; `Params.get`, `Params.u64`; the variant's fields are the types |
| splat `$` | `*rest`, last in a pattern, none or many segments |
| search params, validated | `Location.search` (`Search`), read in `parse` into the variant's fields; `parse` returning `.None` is the validation |
| nested routes | a variant holding a child enum, its pattern ending in a rest the child parses (test 30) |
| not found | `resolve` gives `.None`, or your `parse` gives a `Missing` variant |
| `beforeLoad`, `redirect()` | `History.go(to, guard)`, `Guard.Redirect { to }`, `Guard.Refuse` |
| loaders, pending | not route's: the guard reads your state; `admit`, `hold`, `land` (2.4) |
| history, `router.history.back()` | `History<R>`: `push`, `replace`, `back`, `forward`, `reset` |
| `<Link to>`, `href` | `Route.path(r)`, `route.href(path, search)`, `History.open(href)` |
| `routeTree.gen.ts` | none: the enum is the tree, the compiler checks every `match` on it |

What Blood changes: there is no code generation and no string-typed `to`. A route is a value of
your enum, so a link to a route that does not exist does not compile, and `round_trips(r)` is the
property test that the address of every route names it again.

### 2.2 Signatures

Doc comments are on each definition in section 3.

```blood
pub fn segments(path: str) -> Option<Vec<str>>
pub fn joined(segs: [str]) -> Option<str>
pub enum Part
pub struct Pattern
pub fn Pattern.new(text: str) -> Option<Pattern>
pub fn Pattern.parts(p: Pattern) -> [Part] from
pub fn Pattern.matches(p: Pattern, path: str) -> Option<Params>
pub fn Pattern.fill(p: Pattern, params: Params) -> Option<str>
pub fn Pattern.beats(a: Pattern, b: Pattern) -> bool
pub struct Match
pub fn pick(patterns: [Pattern], path: str) -> Option<Match>
pub struct Params
pub fn Params.new() -> Params
pub fn Params.with(move p: Params, name: str, value: str) -> Params
pub fn Params.set(mut p: Params, name: str, value: str)
pub fn Params.get(p: Params, name: str) -> Option<str>
pub fn Params.u64(p: Params, name: str) -> Option<u64>
pub fn Params.len(p: Params) -> u64
pub struct Search
pub fn Search.new() -> Search
pub fn Search.parse(query: str) -> Option<Search>
pub fn Search.encode(s: Search) -> str
pub fn Search.get(s: Search, key: str) -> Option<str>
pub fn Search.all(s: Search, key: str) -> Vec<str>
pub fn Search.u64(s: Search, key: str) -> Option<u64>
pub fn Search.with(move s: Search, key: str, value: str) -> Search
pub fn Search.without(move s: Search, key: str) -> Search
pub fn Search.is_empty(s: Search) -> bool
pub fn Search.len(s: Search) -> u64
pub struct Location
pub fn Location.parse(href: str) -> Option<Location>
pub fn Location.href(l: Location) -> str
pub fn Location.segments(l: Location) -> Vec<str>
pub fn href(path: str, search: Search) -> str
pub trait Route
pub fn resolve<R: Route>(href: str) -> Option<R>
pub fn round_trips<R: Route + std.Eq>(r: R) -> bool
pub const HISTORY_CAP: u64 = 128
pub const REDIRECTS_MAX: u64 = 8
pub enum Guard<R>
pub enum Went
pub struct History<R: Discard>
pub fn History.new<R>(move home: R) -> History<R>
pub fn History.bounded<R>(move home: R, cap: u64) -> History<R>
pub fn History.now<R>(h: History<R>) -> view R from
pub fn History.trail<R>(h: History<R>) -> [R] from
pub fn History.len<R>(h: History<R>) -> u64
pub fn History.can_back<R>(h: History<R>) -> bool
pub fn History.can_forward<R>(h: History<R>) -> bool
pub fn History.push<R: std.Eq>(mut h: History<R>, move to: R) -> bool
pub fn History.replace<R>(mut h: History<R>, move to: R)
pub fn History.back<R>(mut h: History<R>) -> bool
pub fn History.forward<R>(mut h: History<R>) -> bool
pub fn History.back_to<R>(mut h: History<R>, keep: R -> bool) -> bool
pub fn History.reset<R>(mut h: History<R>) -> bool
pub fn History.admit<R>(h: History<R>, move to: R, guard: (R, R) -> Guard<R>) -> Option<R>
pub fn History.go<R: std.Eq>(mut h: History<R>, move to: R, guard: (R, R) -> Guard<R>) -> Went
pub fn History.open<R: Route + std.Eq>(mut h: History<R>, href: str) -> bool
pub fn History.hold<R>(mut h: History<R>, move to: R)
pub fn History.held<R: std.Clone>(h: History<R>) -> Option<R>
pub fn History.land<R: std.Eq>(mut h: History<R>) -> bool
```

`Route` is:

```blood
pub trait Route {
    /// The address of a route: a path that starts with "/", then "?" and its search params when it has any.
    fn path(r: Self) -> str
    /// The route an address names, none when it names no route.
    fn parse(at: Location) -> Option<Self>
}
```

### 2.3 What was settled

**Percent-encoding, both ways.** `std.url` does the work; nothing is hand-written. A path segment
is decoded with `std.url.decode_segment` ("+" stays "+", "%2F" becomes a "/" inside one segment
and never splits it) and encoded with `std.url.encode_component` (everything but unreserved
characters, a space as "%20"). A search key or value is decoded with `std.url.decode_component`
("+" is a space, as forms send it) and encoded with `encode_component` (so a "+" is written
"%2B" and reads back). Property (test 27, seeded): whatever a parameter holds, `matches(fill(v))`
gives `v` back.

**Malformed paths.** One rule everywhere (`segments`): empty segments are skipped ("//a///b/" is
"/a/b"); a bad escape ("%zz", "%4"), bytes that are not UTF-8 ("%FF"), a control character
("%00", "%0A") and a dot segment ("." or "..", written plainly or as "%2e%2e") make the whole path
malformed, which matches no pattern and parses to no `Location`. A dot segment is refused rather
than resolved: an address that needs resolving was not made by `Route.path`. `Location.parse`
also refuses what does not start with "/" (an empty address, "?x=1" and "#top" are the root), so
"https://example.com/a" and "chats/7" are none. Matching is case-sensitive.

**Search params.** `Search` is an ordered list of pairs. `get` is the first value of a key, `all`
every value, `u64` digits only, `with` sets a key's only value (at the end), `without` drops a
key. A key with no "=" has the value "". Empty fields ("a=1&&b=2&") are skipped. `encode` writes
no "?"; `href(path, search)` adds it only when there are params. Typed search params are the
variant's fields: `parse` reads them with defaults (`at.search.u64("page") ?? 1`) or refuses.

**Precedence when several patterns match.** `pick(patterns, path)` takes the most exact, the
order of the list deciding only ties. Segment by segment, from the left: fixed text beats a
parameter, a parameter beats a rest, and a pattern that ends beats one whose rest goes on
(`Pattern.beats`). So "/chats/new" beats "/chats/:id" beats "/chats/*more" beats "/*rest"
wherever they stand in the list (test 29). This is TanStack's and every web router's rule; the
alternative, first match wins, makes the order of a list a hidden part of the program.

**The bound on history.** `HISTORY_CAP` = 128 routes, `History.bounded(home, cap)` for another
(at least 2). Past it a push drops the oldest route after home. Home is never dropped, so
`reset` and "back to the start" always have somewhere to go. Routes hold values (a chat's id, a
query), so an unbounded history is a leak in a window that runs for weeks.

**Reset.** `reset()` goes home and drops everything else, the held route too; it says whether
anything changed.

**Back and forward are not guarded.** They go to a route that was already admitted. An app whose
rules changed since (a sign-out) calls `reset` or `back_to`, which is what a sign-out should do
anyway. `replace` is not guarded either: it is the app correcting where it is.

### 2.4 Guards and loading

`route` names no `flow`. The two meet in the app, in three steps, all proved (tests 12 and 13):

1. The guard is the app's closure, so it reads the app's own state, a `flow.Resource`'s phase
   among it: `Guard.Refuse` for data that failed, `Guard.Redirect` to a sign-in.
2. `h.admit(to, guard)` asks the guard without moving and gives the route that would be gone to
   (after redirects). When its data is in, `h.push(r)`; when it is not, `h.hold(r)` and start
   the fetch. The screen stays on the old route, and `h.held()` says what is coming (for a
   progress mark).
3. When the data lands, the app calls `h.land()`, which pushes the held route. Any navigation
   in between (`push`, `replace`, `back`, `forward`, `back_to`, `reset`, `go`, another
   `hold`) lets go of what was held, so of two clicks the later wins and a slow answer for the
   first lands nothing.

In an app with `flow`, step 3 is one line in the handler of the message its `Jobs` deliver.
Nothing in `route` waits, runs or stores a closure.

## 3. route: the code

`pkg/route/package.blood` is `Package { name: "route" version: "0.1.0" }` (direction E renames
it; the namespace stays `route`). Seven source files and seven test files, flat.

`route/path.blood`

```blood
namespace route

// Paths as text: split into segments, each percent-decoded on the way in and percent-encoded on
// the way out, so a parameter may hold any text (a space, a slash, a question mark) and still be
// one segment. Dot segments are refused, never resolved: no path read here climbs out of its root.

/// The decoded segments of a path such as "/chats/a%20b/": empty segments (a doubled or trailing
/// slash) are skipped. None when the path is malformed: a bad or cut percent escape, bytes that
/// are not UTF-8 once decoded, a control character, or a "." or ".." segment.
pub fn segments(path: str) -> Option<Vec<str>> {
    let out: Vec<str> = []
    for raw in path.split("/") {
        if raw.is_empty() { continue }
        let seg = decoded(raw)?
        if !sound(seg) { return .None }
        out.push(move seg)
    }
    .Some(out)
}

/// The path of these segments, each percent-encoded: "/" for none. None when a segment could not
/// be read back: an empty one, "." or "..", or one holding a control character.
pub fn joined(segs: [str]) -> Option<str> {
    let out = ""
    for seg in segs {
        if !sound(seg) { return .None }
        out.push("/")
        std.url.encode_component(mut out, seg)
    }
    if out.is_empty() { out.push("/") }
    .Some(out)
}

/// One percent-encoded piece decoded ("+" stays a plus), or none when it is malformed.
priv fn decoded(raw: str) -> Option<str> {
    let out = ""
    try { std.url.decode_segment(raw, mut out)? } catch { std.Malformed { .. } => return .None }
    .Some(out)
}

/// Whether a decoded segment can be part of a path: not empty, not a dot segment, no control
/// character.
priv fn sound(seg: str) -> bool {
    if seg.is_empty() || seg == "." || seg == ".." { return false }
    for i in 0..seg.len() {
        let b = seg.byte(i)
        if b < 32u8 || b == 127u8 { return false }
    }
    true
}

/// Where `what` first is in `text`, or the text's length when it is not there.
priv fn index_of(text: str, what: str) -> u64 {
    try { text.find(what)? } catch { NotFound { .. } => text.len() }
}
```

`route/pattern.blood`

```blood
namespace route

/// One part of a path pattern: fixed text, a named parameter, or the rest of the path.
@derive(Eq, Show)
pub enum Part { Lit { text: str }, Param { name: str }, Rest { name: str } }

/// A path pattern such as "/chats/:id/turn/:n" or "/files/*path": a segment that starts with a
/// colon is a parameter of that name (exactly one segment), one that starts with a star takes the
/// rest of the path (none, one or many segments) and must come last, anything else is fixed text.
@derive(Eq, Show)
pub struct Pattern { priv parts: Vec<Part> }

/// The pattern this text spells, or none when it is malformed: a parameter with no name or a name
/// that is not letters, digits and underscores, a name used twice, a rest that is not last, or
/// fixed text that could never match (a dot segment, a control character). Fixed text is written
/// as it reads, not percent-encoded: "/my files" matches the path "/my%20files".
pub fn Pattern.new(text: str) -> Option<Pattern> {
    let parts: Vec<Part> = []
    let names: Vec<str> = []
    for seg in text.split("/") {
        if seg.is_empty() { continue }
        if parts.len() > 0 && parts[parts.len() - 1] is Part.Rest { .. } { return .None }
        if seg.starts_with(":") || seg.starts_with("*") {
            let name = seg[1..seg.len()].clone()
            if !named(name) || names.contains(name) { return .None }
            names.push(name.clone())
            if seg.starts_with(":") { parts.push(Part.Param { name }) } else { parts.push(Part.Rest { name }) }
        } else {
            if !sound(seg) { return .None }
            parts.push(Part.Lit { text: seg.clone() })
        }
    }
    .Some(Pattern { parts })
}

/// Whether a parameter's name is one: letters, digits and underscores, at least one.
priv fn named(name: str) -> bool {
    if name.is_empty() { return false }
    for i in 0..name.len() {
        let b = name.byte(i)
        let ok = (b >= 'a' && b <= 'z') || (b >= 'A' && b <= 'Z') || (b >= '0' && b <= '9') || b == '_'
        if !ok { return false }
    }
    true
}

/// The pattern's parts, in order.
pub fn Pattern.parts(p: Pattern) -> [Part] from { p } { p.parts.view_of() }

/// The parameters a path gives this pattern, or none when it does not match. The path is the
/// part of an address before its "?" (`Location.path`), percent-encoded or not; each parameter is
/// decoded, and a malformed path (see `segments`) matches nothing. A trailing slash and doubled
/// slashes are ignored.
pub fn Pattern.matches(p: Pattern, path: str) -> Option<Params> {
    let segs = segments(path)?
    let out = Params.new()
    let i: u64 = 0
    for part in p.parts {
        match part {
            Part.Lit { text } => {
                if i >= segs.len() || segs[i] != text { return .None }
                i += 1
            },
            Part.Param { name } => {
                if i >= segs.len() { return .None }
                out.set(name, segs[i])
                i += 1
            },
            Part.Rest { name } => {
                let rest = ""
                while i < segs.len() {
                    if !rest.is_empty() { rest.push("/") }
                    rest.push(segs[i])
                    i += 1
                }
                out.set(name, rest)
            },
        }
    }
    if i == segs.len() { .Some(out) } else { .None }
}

/// The path this pattern makes of these parameters, each percent-encoded, so that `matches` gives
/// them back. None when a parameter is missing, or its value could not be read back: an empty
/// one, "." or "..", or one holding a control character. A rest's value is split at its slashes
/// (an empty one adds nothing).
pub fn Pattern.fill(p: Pattern, params: Params) -> Option<str> {
    let segs: Vec<str> = []
    for part in p.parts {
        match part {
            Part.Lit { text } => segs.push(text.clone()),
            Part.Param { name } => segs.push(params.get(name)?),
            Part.Rest { name } => {
                let rest = params.get(name)?
                for seg in rest.split("/") {
                    if !seg.is_empty() { segs.push(seg.clone()) }
                }
            },
        }
    }
    joined(segs)
}

/// How exact the part at `i` is: the path's end 3, fixed text 2, a parameter 1, a rest 0.
priv fn weight(p: Pattern, i: u64) -> u64 {
    if i >= p.parts.len() { return 3 }
    match p.parts[i] {
        Part.Lit { .. } => 2,
        Part.Param { .. } => 1,
        Part.Rest { .. } => 0,
    }
}

/// Whether `a` is more exact than `b`: at the first part where they differ, fixed text beats a
/// parameter, a parameter beats a rest, and ending beats going on.
pub fn Pattern.beats(a: Pattern, b: Pattern) -> bool {
    let n = std.num.max(a.parts.len(), b.parts.len())
    for i in 0..n {
        let (x, y) = (weight(a, i), weight(b, i))
        if x != y { return x > y }
    }
    false
}

/// Which pattern a path matched, and its parameters.
@derive(Eq, Show)
pub struct Match { index: u64, params: Params }

/// The most exact of these patterns that matches the path (`Pattern.beats`), the earlier of two
/// equally exact; none when none matches. So the order they are listed in does not matter unless
/// two are the same shape.
pub fn pick(patterns: [Pattern], path: str) -> Option<Match> {
    let best: Option<Match> = .None
    for i in 0..patterns.len() {
        let params = patterns[i].matches(path) ?? continue
        if best is .Some(m) && !patterns[i].beats(patterns[m.index]) { continue }
        best = .Some(Match { index: i, params })
    }
    best
}
```

`route/params.blood`

```blood
namespace route

/// Named values, in order: the parameters a path gave a pattern, or the ones to fill it with.
@derive(Eq, Show)
pub struct Params { priv list: Vec<(str, str)> = [] }

/// No parameters.
pub fn Params.new() -> Params { Params {} }

/// These parameters and one more (a name already there takes the new value).
pub fn Params.with(move p: Params, name: str, value: str) -> Params {
    p.set(name, value)
    p
}

/// Sets a parameter, in place of one of the same name or after the others.
pub fn Params.set(mut p: Params, name: str, value: str) {
    for kv in mut p.list {
        if kv.0 == name {
            kv.1 = value.clone()
            return
        }
    }
    p.list.push((name.clone(), value.clone()))
}

/// A parameter's value.
pub fn Params.get(p: Params, name: str) -> Option<str> {
    for kv in p.list { if kv.0 == name { return .Some(kv.1.clone()) } }
    .None
}

/// A parameter as a whole number, or none when it is missing or is not one (digits only).
pub fn Params.u64(p: Params, name: str) -> Option<u64> { number(p.get(name)?) }

/// How many there are.
pub fn Params.len(p: Params) -> u64 { p.list.len() }

/// Text that is digits only as a number: none for "", a sign, a space, or one too large.
priv fn number(text: str) -> Option<u64> {
    if text.is_empty() { return .None }
    for i in 0..text.len() {
        if text.byte(i) < '0' || text.byte(i) > '9' { return .None }
    }
    try { .Some(std.num.parse_u64(text)?) } catch { std.Malformed { .. } => .None, std.Overflow { .. } => .None }
}
```

`route/search.blood`

```blood
namespace route

/// An address's search params (its query): keys and values in the order written. A key may be
/// there more than once.
@derive(Eq, Show)
pub struct Search { priv list: Vec<(str, str)> = [] }

/// No search params.
pub fn Search.new() -> Search { Search {} }

/// The search params a query spells ("tab=files&q=a+b", with or without its "?"): each key and
/// value decoded, a "+" a space, a key with no "=" an empty value, empty fields skipped. None
/// when an escape is malformed or the bytes are not UTF-8 once decoded.
pub fn Search.parse(query: str) -> Option<Search> {
    let out = Search {}
    for field in query.split("&") {
        // The "?" an address has before its query is the first field's, if it came along.
        let from: u64 = if out.list.is_empty() && field.starts_with("?") { 1 } else { 0 }
        if field.len() == from { continue }
        let cut = index_of(field, "=")
        let key = form_decoded(field[from..cut])?
        let value = if cut < field.len() { form_decoded(field[cut + 1..field.len()])? } else { "" }
        out.list.push((key, value))
    }
    .Some(out)
}

/// One key or value decoded as a form's ("+" is a space), or none when it is malformed.
priv fn form_decoded(raw: str) -> Option<str> {
    let out = ""
    try { std.url.decode_component(raw, mut out)? } catch { std.Malformed { .. } => return .None }
    .Some(out)
}

/// The query these spell, with no "?": "" for none; every key and value percent-encoded (a space
/// is "%20"), in order, so that `parse` gives them back.
pub fn Search.encode(s: Search) -> str {
    let out = ""
    for kv in s.list {
        if !out.is_empty() { out.push("&") }
        std.url.encode_component(mut out, kv.0)
        out.push("=")
        std.url.encode_component(mut out, kv.1)
    }
    out
}

/// The first value of a key.
pub fn Search.get(s: Search, key: str) -> Option<str> {
    for kv in s.list { if kv.0 == key { return .Some(kv.1.clone()) } }
    .None
}

/// Every value of a key, in order.
pub fn Search.all(s: Search, key: str) -> Vec<str> {
    let out: Vec<str> = []
    for kv in s.list { if kv.0 == key { out.push(kv.1.clone()) } }
    out
}

/// The first value of a key as a whole number, or none when it is missing or is not one.
pub fn Search.u64(s: Search, key: str) -> Option<u64> { number(s.get(key)?) }

/// These and one more: the key's only value from now on, after the others.
pub fn Search.with(move s: Search, key: str, value: str) -> Search {
    let kept = s.list.filter(|kv| kv.0 != key)
    kept.push((key.clone(), value.clone()))
    Search { list: kept }
}

/// These without a key.
pub fn Search.without(move s: Search, key: str) -> Search {
    Search { list: s.list.filter(|kv| kv.0 != key) }
}

/// Whether there are none.
pub fn Search.is_empty(s: Search) -> bool { s.list.is_empty() }

/// How many there are.
pub fn Search.len(s: Search) -> u64 { s.list.len() }
```

`route/location.blood`

```blood
namespace route

/// An address inside an app, taken apart: "/chats/7?tab=files#end" is the path "/chats/7", the
/// search params tab=files and the hash "end".
@derive(Eq, Show)
pub struct Location {
    /// The path, percent-encoded and normal: a leading slash, no trailing or doubled one.
    path: str
    search: Search = Search {}
    /// The text after "#", decoded; "" for none.
    hash: str = ""
}

/// The address this text spells, or none when it is malformed: a path that does not start with
/// "/" (an empty one is "/"), or anything `segments` and `Search.parse` refuse. The path comes
/// out normal, so "/a//b/" and "/a/b" are the same location.
pub fn Location.parse(href: str) -> Option<Location> {
    let hash_at = index_of(href, "#")
    let hash = if hash_at < href.len() { decoded(href[hash_at + 1..href.len()])? } else { "" }
    let query_at = index_of(href[0..hash_at], "?")
    let search = if query_at < hash_at { Search.parse(href[query_at + 1..hash_at])? } else { Search {} }
    if query_at > 0 && !href.starts_with("/") { return .None }
    let path = joined(segments(href[0..query_at])?)?
    .Some(Location { path, search, hash })
}

/// The address as text: the path, then "?" and the search params when there are any, then "#"
/// and the hash when there is one. `parse` gives the same location back.
pub fn Location.href(l: Location) -> str {
    let out = href(l.path, l.search)
    if !l.hash.is_empty() {
        out.push("#")
        std.url.encode_component(mut out, l.hash)
    }
    out
}

/// The path's segments, decoded.
pub fn Location.segments(l: Location) -> Vec<str> { segments(l.path) ?? [] }

/// A path (already encoded, as `Pattern.fill` gives it) with its search params: the path alone
/// when there are none.
pub fn href(path: str, search: Search) -> str {
    let out = path.clone()
    if !search.is_empty() {
        out.push("?")
        out.push(search.encode())
    }
    out
}
```

`route/route.blood`

```blood
namespace route

/// What an app's route type gives: its address, and the route an address names. The app's routes
/// are one enum, a variant a page, its fields the page's parameters; a nested route is a variant
/// whose field is another such enum. The law, which `round_trips` tests: `resolve(r.path())` is
/// `r`, for every route.
pub trait Route {
    /// The route's address: its path, and its search params after a "?" (`href`).
    fn path(r: Self) -> str
    /// The route this location names, or none.
    fn parse(at: Location) -> Option<Self>
}

/// The route an address names: none when the address is malformed or names no route.
pub fn resolve<R: Route>(href: str) -> Option<R> {
    let at = Location.parse(href)?
    Route.parse<R>(at)
}

/// Whether a route's address names that route again: the test to run over every variant.
pub fn round_trips<R: Route + std.Eq>(r: R) -> bool {
    let back: Option<R> = resolve<R>(Route.path<R>(r))
    if back is .Some(b) { b == r } else { false }
}
```

`route/history.blood`

```blood
namespace route

/// How many routes a history keeps unless told otherwise (`History.bounded`).
pub const HISTORY_CAP: u64 = 128

/// How many redirects in a row a guard may answer with before the navigation is refused.
pub const REDIRECTS_MAX: u64 = 8

/// What a guard says of a navigation: let it through, send it elsewhere, or refuse it.
@derive(Eq, Show, Copy)
pub enum Guard<R> { Pass, Redirect { to: R }, Refuse }

/// What a navigation did.
@derive(Eq, Show, Copy)
pub enum Went {
    /// It went where it was asked to.
    Moved
    /// A guard sent it elsewhere, and it went there.
    Redirected
    /// It was already there: nothing moved.
    Same
    /// A guard refused it, or redirected more than `REDIRECTS_MAX` times in a row.
    Refused
}

/// Where the app is and where it was: routes in the order visited, with a place among them. The
/// first route is home: it is never dropped, and `reset` goes back to it. At most `cap` routes are
/// kept; past that the oldest after home is dropped, so Back reaches home sooner.
pub struct History<R: Discard> {
    priv stack: Vec<R>
    priv at: u64 = 0
    priv cap: u64 = HISTORY_CAP
    priv held: Option<R> = .None
}

/// A history at `home`, keeping `HISTORY_CAP` routes.
pub fn History.new<R>(move home: R) -> History<R> { History { stack: [home] } }

/// A history at `home` that keeps at most `cap` routes (two at least: home and where it is).
pub fn History.bounded<R>(move home: R, cap: u64) -> History<R> { History { stack: [home], cap: std.num.max(cap, 2) } }

/// The route it is at.
pub fn History.now<R>(h: History<R>) -> view R from { h } { h.stack[h.at] }

/// The routes from home to where it is, in order: what Back would go through, last first.
pub fn History.trail<R>(h: History<R>) -> [R] from { h } { h.stack.view_of()[0..h.at + 1] }

/// How many routes it keeps, those Forward leads to as well.
pub fn History.len<R>(h: History<R>) -> u64 { h.stack.len() }

/// Whether Back has somewhere to go.
pub fn History.can_back<R>(h: History<R>) -> bool { h.at > 0 }

/// Whether Forward has somewhere to go.
pub fn History.can_forward<R>(h: History<R>) -> bool { h.at + 1 < h.stack.len() }

/// Goes to `to`, dropping what Forward led to, and whatever was held. Already there: nothing
/// moves, and false.
pub fn History.push<R: std.Eq>(mut h: History<R>, move to: R) -> bool {
    h.held = .None
    if h.stack[h.at] == to { return false }
    h.stack.truncate(h.at + 1)
    h.stack.push(move to)
    h.at += 1
    if h.stack.len() > h.cap {
        let _ = h.stack.remove(1) ?? return true
        h.at -= 1
    }
    true
}

/// Puts `to` in place of the route it is at: Back and Forward lead where they did.
pub fn History.replace<R>(mut h: History<R>, move to: R) {
    h.held = .None
    h.stack[h.at] = move to
}

/// One route back; false at home.
pub fn History.back<R>(mut h: History<R>) -> bool {
    h.held = .None
    if h.at == 0 { return false }
    h.at -= 1
    true
}

/// One route forward; false with nothing ahead.
pub fn History.forward<R>(mut h: History<R>) -> bool {
    h.held = .None
    if h.at + 1 >= h.stack.len() { return false }
    h.at += 1
    true
}

/// Back until `keep` says yes to the route it is at, or home; whether it moved. What it left is
/// dropped, as a closed panel is: Forward does not lead back there.
pub fn History.back_to<R>(mut h: History<R>, keep: R -> bool) -> bool {
    h.held = .None
    let was = h.at
    while h.at > 0 && !keep(h.stack[h.at]) { h.at -= 1 }
    if h.at == was { return false }
    h.stack.truncate(h.at + 1)
    true
}

/// Back home, dropping every other route; false when it was there with nothing else kept.
pub fn History.reset<R>(mut h: History<R>) -> bool {
    h.held = .None
    if h.stack.len() == 1 { return false }
    h.stack.truncate(1)
    h.at = 0
    true
}

/// The route a navigation to `to` would end at, by `guard`, or none when it is refused. The guard
/// is given where the history is and where it would go; a redirect is asked about again, up to
/// `REDIRECTS_MAX` in a row. Nothing moves.
pub fn History.admit<R>(h: History<R>, move to: R, guard: (R, R) -> Guard<R>) -> Option<R> {
    let (next, _) = admitted(h, move to, guard)?
    .Some(next)
}

/// Goes to `to` if `guard` lets it (`admit`), or where the guard sends it.
pub fn History.go<R: std.Eq>(mut h: History<R>, move to: R, guard: (R, R) -> Guard<R>) -> Went {
    let (next, redirected) = admitted(h, move to, guard) ?? return .Refused
    if !h.push(move next) { return .Same }
    if redirected { .Redirected } else { .Moved }
}

/// Where the guard lets a navigation end, and whether it was redirected there.
priv fn admitted<R>(h: History<R>, move to: R, guard: (R, R) -> Guard<R>) -> Option<(R, bool)> {
    let next = move to
    let redirected = false
    for _ in 0..REDIRECTS_MAX + 1 {
        match guard(h.stack[h.at], next) {
            Guard.Pass => return .Some((next, redirected)),
            Guard.Refuse => return .None,
            Guard.Redirect { to: other } => {
                next = other
                redirected = true
            },
        }
    }
    .None
}

/// Goes to the route an address names, if it names one (no guard: `resolve` then `go` for one).
pub fn History.open<R: Route + std.Eq>(mut h: History<R>, href: str) -> bool {
    let to: R = resolve<R>(href) ?? return false
    h.push(move to)
}

/// Holds `to` as the route to go to once something it waits for is there (its data, a sign-in):
/// the history stays where it is until `land`. Any other navigation lets go of it, so of two
/// navigations the later one wins, whichever's data comes first.
pub fn History.hold<R>(mut h: History<R>, move to: R) { h.held = .Some(to) }

/// The route held, if one is.
pub fn History.held<R: std.Clone>(h: History<R>) -> Option<R> { h.held.clone() }

/// Goes to the route held, and holds none; false when none was held or it is already there.
pub fn History.land<R: std.Eq>(mut h: History<R>) -> bool {
    let held = move h.held
    h.held = .None
    let to = held ?? return false
    h.push(move to)
}
```

### 3.1 route's tests

`route/path_tests.blood`

```blood
namespace route

test "segments decode, skip empties and refuse what is malformed" {
    assert segments("/chats/a%20b/") == .Some(["chats", "a b"])
    assert segments("") == .Some([])
    assert segments("//a///b") == .Some(["a", "b"])
    assert segments("/a%2Fb") == .Some(["a/b"])
    assert segments("/a+b") == .Some(["a+b"])
    assert segments("/%zz") == .None
    assert segments("/%4") == .None
    assert segments("/%FF") == .None
    assert segments("/a/../b") == .None
    assert segments("/a/./b") == .None
    assert segments("/%2e%2e/b") == .None
    assert segments("/a%00b") == .None
    assert segments("/a%0Ab") == .None
}

test "joined encodes each segment and refuses what would not read back" {
    assert joined([]) == .Some("/")
    assert joined(["chats", "a b"]) == .Some("/chats/a%20b")
    assert joined(["a/b", "c?d#e"]) == .Some("/a%2Fb/c%3Fd%23e")
    assert joined(["a", ""]) == .None
    assert joined([".."]) == .None
    assert joined(["a\nb"]) == .None
    assert segments(joined(["привіт", "a b/c"]) ?? "") == .Some(["привіт", "a b/c"])
}
```

`route/pattern_tests.blood`

```blood
namespace route

priv fn pat(text: str) -> Pattern { Pattern.new(text) ?? Pattern { parts: [] } }

test "a pattern is fixed text, parameters and a rest" {
    assert Pattern.new("/chats/:id/turn/:n") == .Some(Pattern { parts: [Part.Lit { text: "chats" }, Part.Param { name: "id" }, Part.Lit { text: "turn" }, Part.Param { name: "n" }] })
    assert Pattern.new("/files/*path") == .Some(Pattern { parts: [Part.Lit { text: "files" }, Part.Rest { name: "path" }] })
    assert Pattern.new("/") == .Some(Pattern { parts: [] })
    assert Pattern.new("") == .Some(Pattern { parts: [] })
    assert Pattern.new("chats//:id/") == Pattern.new("/chats/:id")
    assert pat("/a/:b").parts().len() == 2
}

test "a malformed pattern is none" {
    assert Pattern.new("/chats/:") == .None
    assert Pattern.new("/files/*") == .None
    assert Pattern.new("/chats/:my-id") == .None
    assert Pattern.new("/a/:id/b/:id") == .None
    assert Pattern.new("/a/:x/*x") == .None
    assert Pattern.new("/files/*path/more") == .None
    assert Pattern.new("/a/../b") == .None
    assert Pattern.new("/a/./b") == .None
    assert Pattern.new("/a\tb") == .None
}

test "a path matches by its segments" {
    let p = pat("/chats/:id/turn/:n")
    assert p.matches("/chats/7/turn/3") == .Some(Params.new().with("id", "7").with("n", "3"))
    assert p.matches("/chats/7/turn/3/") == .Some(Params.new().with("id", "7").with("n", "3"))
    assert p.matches("chats//7/turn/3") == .Some(Params.new().with("id", "7").with("n", "3"))
    assert p.matches("/chats/7/turn") == .None
    assert p.matches("/chats/7/turn/3/4") == .None
    assert p.matches("/Chats/7/turn/3") == .None
    assert p.matches("") == .None
    assert pat("/").matches("") == .Some(Params.new())
    assert pat("/").matches("/") == .Some(Params.new())
    assert pat("/").matches("/a") == .None
}

test "parameters are decoded, and a malformed path matches nothing" {
    let p = pat("/tags/:tag")
    assert p.matches("/tags/a%20b") == .Some(Params.new().with("tag", "a b"))
    assert p.matches("/tags/a%2Fb") == .Some(Params.new().with("tag", "a/b"))
    assert p.matches("/tags/a+b") == .Some(Params.new().with("tag", "a+b"))
    assert p.matches("/tags/%D0%BF%D1%80") == .Some(Params.new().with("tag", "пр"))
    assert p.matches("/tags/%zz") == .None
    assert p.matches("/tags/%E0%A4") == .None
    assert p.matches("/tags/..") == .None
    assert p.matches("/tags/%2E%2E") == .None
    assert pat("/my files/:n").matches("/my%20files/1") == .Some(Params.new().with("n", "1"))
}

test "a rest takes what is left, none or many" {
    let p = pat("/files/*path")
    assert p.matches("/files/a/b/c.txt") == .Some(Params.new().with("path", "a/b/c.txt"))
    assert p.matches("/files") == .Some(Params.new().with("path", ""))
    assert p.matches("/files/") == .Some(Params.new().with("path", ""))
    assert p.matches("/files/a%20b/c") == .Some(Params.new().with("path", "a b/c"))
    assert p.matches("/files/a/../b") == .None
    assert p.matches("/other/a") == .None
    assert pat("/*all").matches("/") == .Some(Params.new().with("all", ""))
}

test "fill is the way back from matches" {
    let p = pat("/chats/:id/turn/:n")
    assert p.fill(Params.new().with("id", "7").with("n", "3")) == .Some("/chats/7/turn/3")
    assert p.fill(Params.new().with("id", "7")) == .None
    assert p.fill(Params.new().with("id", "").with("n", "3")) == .None
    assert p.fill(Params.new().with("id", "..").with("n", "3")) == .None
    assert pat("/").fill(Params.new()) == .Some("/")
    let tag = pat("/tags/:tag")
    assert tag.fill(Params.new().with("tag", "a b/c?d#e%")) == .Some("/tags/a%20b%2Fc%3Fd%23e%25")
    assert tag.matches(tag.fill(Params.new().with("tag", "a b/c?d#e%")) ?? "") == .Some(Params.new().with("tag", "a b/c?d#e%"))
    let files = pat("/files/*path")
    assert files.fill(Params.new().with("path", "a b/c.txt")) == .Some("/files/a%20b/c.txt")
    assert files.fill(Params.new().with("path", "")) == .Some("/files")
    assert files.fill(Params.new().with("path", "a/../b")) == .None
}

test "what a parameter holds reads back whatever it is" (seed: u64) {
    let rng = std.rand.seeded(seed)
    let p = pat("/x/:v/y")
    let pool = ["a", " ", "/", "?", "#", "%", "+", "&", "=", "п", "é", "😀", ".", "~", ":", "*"]
    for _ in 0..200 {
        let v = ""
        for _ in 0..(1 + rng.below(6)) { v.push(pool[rng.below(pool.len())]) }
        if v == "." || v == ".." { continue }
        let path = p.fill(Params.new().with("v", v)) ?? ""
        assert p.matches(path) == .Some(Params.new().with("v", v))
    }
}

test "a parameter as a number" {
    let p = Params.new().with("id", "42").with("neg", "-1").with("pad", "007").with("big", "99999999999999999999").with("word", "x1").with("plus", "+7").with("none", "")
    assert p.u64("id") == .Some(42)
    assert p.u64("pad") == .Some(7)
    assert p.u64("neg") == .None
    assert p.u64("big") == .None
    assert p.u64("word") == .None
    assert p.u64("plus") == .None
    assert p.u64("none") == .None
    assert p.u64("missing") == .None
    assert p.get("missing") == .None
    assert p.len() == 7
    assert Params.new().with("a", "1").with("a", "2") == Params.new().with("a", "2")
}

test "of several patterns that match, the most exact is picked" {
    let table = [pat("/*rest"), pat("/chats/:id"), pat("/chats/new"), pat("/chats/:id/*more"), pat("/"), pat("/:any")]
    assert pick(table, "/chats/new") == .Some(Match { index: 2, params: Params.new() })
    assert pick(table, "/chats/7") == .Some(Match { index: 1, params: Params.new().with("id", "7") })
    assert pick(table, "/chats/7/a/b") == .Some(Match { index: 3, params: Params.new().with("id", "7").with("more", "a/b") })
    assert pick(table, "/") == .Some(Match { index: 4, params: Params.new() })
    assert pick(table, "/about") == .Some(Match { index: 5, params: Params.new().with("any", "about") })
    assert pick(table, "/a/b/c") == .Some(Match { index: 0, params: Params.new().with("rest", "a/b/c") })
    assert pick(table, "/%zz") == .None
    assert pick([pat("/a/:x"), pat("/a/:y")], "/a/1") == .Some(Match { index: 0, params: Params.new().with("x", "1") })
    assert pick([pat("/a")], "/b") == .None
    assert pick([], "/") == .None
    assert pat("/a/b").beats(pat("/a/:x")) && pat("/a/:x").beats(pat("/a/*x")) && pat("/a").beats(pat("/a/*x")) && !pat("/a/:x").beats(pat("/a/:y"))
}
```

`route/search_tests.blood`

```blood
namespace route

test "a query is read into keys and values in order" {
    let s = Search.parse("tab=files&q=a+b&q=c%20d&flag&empty=") ?? Search.new()
    assert s.len() == 5
    assert s.get("tab") == .Some("files")
    assert s.get("q") == .Some("a b")
    assert s.all("q") == ["a b", "c d"]
    assert s.get("flag") == .Some("")
    assert s.get("empty") == .Some("")
    assert s.get("missing") == .None
    assert s.all("missing").is_empty()
    assert Search.parse("?a=1") == Search.parse("a=1")
    assert Search.parse("") == .Some(Search.new())
    assert Search.parse("?") == .Some(Search.new())
    assert Search.parse("a=1&&b=2&") == Search.parse("a=1&b=2")
    assert (Search.parse("a=b=c") ?? Search.new()).get("a") == .Some("b=c")
    assert (Search.parse("=x") ?? Search.new()).get("") == .Some("x")
    assert (Search.parse("k%3D=v%26") ?? Search.new()).get("k=") == .Some("v&")
}

test "a malformed query is none" {
    assert Search.parse("a=%zz") == .None
    assert Search.parse("a=%4") == .None
    assert Search.parse("%FF=1") == .None
}

test "search params are written so that they read back" {
    let s = Search.new().with("q", "a b&c=d").with("tab", "files").with("п", "é+1")
    assert s.encode() == "q=a%20b%26c%3Dd&tab=files&%D0%BF=%C3%A9%2B1"
    assert Search.parse(s.encode()) == .Some(s.clone())
    assert Search.new().encode() == ""
    assert Search.new().is_empty() && !s.is_empty()
}

test "with sets a key's only value, without drops it" {
    let s = Search.parse("a=1&b=2&a=3") ?? Search.new()
    assert s.with("a", "9").encode() == "b=2&a=9"
    let t = Search.parse("a=1&b=2&a=3") ?? Search.new()
    assert t.without("a").encode() == "b=2"
    let u = Search.parse("a=1") ?? Search.new()
    assert u.without("zz").encode() == "a=1"
}

test "a search param as a number" {
    let s = Search.parse("n=12&bad=1x&neg=-3&sp=+4") ?? Search.new()
    assert s.u64("n") == .Some(12)
    assert s.u64("bad") == .None
    assert s.u64("neg") == .None
    assert s.u64("sp") == .None
    assert s.u64("missing") == .None
}
```

`route/location_tests.blood`

```blood
namespace route

test "an address is a path, search params and a hash" {
    let l = Location.parse("/chats/7?tab=files&q=a+b#end") ?? Location { path: "?" }
    assert l.path == "/chats/7"
    assert l.search.get("tab") == .Some("files") && l.search.get("q") == .Some("a b")
    assert l.hash == "end"
    assert l.segments() == ["chats", "7"]
    assert l.href() == "/chats/7?tab=files&q=a%20b#end"
    assert Location.parse(l.href()) == .Some(l)
}

test "the path comes out normal" {
    assert Location.parse("") == .Some(Location { path: "/" })
    assert Location.parse("/") == .Some(Location { path: "/" })
    assert Location.parse("/a//b/") == .Some(Location { path: "/a/b" })
    assert Location.parse("/a%2fb/c%20d") == .Some(Location { path: "/a%2Fb/c%20d" })
    assert Location.parse("/a b") == .Some(Location { path: "/a%20b" })
    assert Location.parse("?x=1") == .Some(Location { path: "/", search: Search.new().with("x", "1") })
    assert Location.parse("#top") == .Some(Location { path: "/", hash: "top" })
    assert Location.parse("/a?#") == .Some(Location { path: "/a" })
    assert Location.parse("/a#b?c=d") == .Some(Location { path: "/a", hash: "b?c=d" })
    assert Location.parse("/a?b=c?d") == .Some(Location { path: "/a", search: Search.new().with("b", "c?d") })
    assert (Location.parse("/a#x%20y") ?? Location { path: "?" }).hash == "x y"
    assert (Location.parse("/a#x%20y") ?? Location { path: "?" }).href() == "/a#x%20y"
}

test "a malformed address is none" {
    assert Location.parse("chats/7") == .None
    assert Location.parse("https://example.com/a") == .None
    assert Location.parse("/a/../b") == .None
    assert Location.parse("/a/%2e%2e/b") == .None
    assert Location.parse("/a/./b") == .None
    assert Location.parse("/%zz") == .None
    assert Location.parse("/a?x=%zz") == .None
    assert Location.parse("/a#%zz") == .None
    assert Location.parse("/a%00") == .None
    assert Location.parse("x?y=1") == .None
}

test "href joins a path and its search params" {
    assert href("/a", Search.new()) == "/a"
    assert href("/a", Search.new().with("k", "v w")) == "/a?k=v%20w"
}
```

`route/route_tests.blood`

```blood
namespace route

// A sample app's routes: a variant a page, a nested enum a nested route, search params as fields.

@derive(Eq, Show, Copy)
priv enum Tab { General, Keys, Machines }

@derive(Eq, Show)
priv enum Page {
    Home
    Chat { id: u64 }
    Turn { id: u64, n: u64 }
    Find { q: str, page: u64 }
    File { path: str }
    Settings { tab: Tab }
    Missing
}

priv fn pages() -> Vec<Pattern> {
    let out: Vec<Pattern> = []
    for text in ["/", "/chats/:id", "/chats/:id/turn/:n", "/find", "/files/*path", "/settings/*tab"] {
        if Pattern.new(text) is .Some(p) { out.push(p) }
    }
    out
}

priv fn tab_path(t: Tab) -> str {
    match t {
        Tab.General => "",
        Tab.Keys => "keys",
        Tab.Machines => "machines",
    }
}

priv fn tab_at(rest: str) -> Option<Tab> {
    if rest == "" { .Some(Tab.General) } else if rest == "keys" { .Some(Tab.Keys) } else if rest == "machines" { .Some(Tab.Machines) } else { .None }
}

impl Route for Page {
    fn path(r: Page) -> str {
        let table = pages()
        let filled = match r {
            Page.Home => table[0].fill(Params.new()),
            Page.Chat { id } => table[1].fill(Params.new().with("id", "$id")),
            Page.Turn { id, n } => table[2].fill(Params.new().with("id", "$id").with("n", "$n")),
            Page.Find { q, page } => return href("/find", Search.new().with("q", q).with("page", "$page")),
            Page.File { path } => table[4].fill(Params.new().with("path", path)),
            Page.Settings { tab } => table[5].fill(Params.new().with("tab", tab_path(tab))),
            Page.Missing => Option.Some("/404"),
        }
        filled ?? "/404"
    }
    fn parse(at: Location) -> Option<Page> {
        let m = pick(pages(), at.path) ?? return .Some(Page.Missing)
        match m.index {
            0 => .Some(Page.Home),
            1 => .Some(Page.Chat { id: m.params.u64("id")? }),
            2 => .Some(Page.Turn { id: m.params.u64("id")?, n: m.params.u64("n")? }),
            3 => .Some(Page.Find { q: at.search.get("q") ?? "", page: at.search.u64("page") ?? 1 }),
            4 => .Some(Page.File { path: m.params.get("path")? }),
            5 => .Some(Page.Settings { tab: tab_at(m.params.get("tab")?)? }),
            _ => .None,
        }
    }
}

test "every route's address names it again" {
    let all = [Page.Home, Page.Chat { id: 7 }, Page.Turn { id: 7, n: 3 }, Page.Find { q: "a b&c", page: 2 }, Page.Find { q: "", page: 1 }, Page.File { path: "src/my file.blood" }, Page.Settings { tab: Tab.General }, Page.Settings { tab: Tab.Keys }, Page.Settings { tab: Tab.Machines }, Page.Missing]
    for r in all { assert round_trips(r) }
    assert Route.path<Page>(Page.Turn { id: 7, n: 3 }) == "/chats/7/turn/3"
    assert Route.path<Page>(Page.Find { q: "a b&c", page: 2 }) == "/find?q=a%20b%26c&page=2"
    assert Route.path<Page>(Page.File { path: "src/my file.blood" }) == "/files/src/my%20file.blood"
    assert Route.path<Page>(Page.Settings { tab: Tab.Keys }) == "/settings/keys"
    assert Route.path<Page>(Page.Settings { tab: Tab.General }) == "/settings"
}

test "an address resolves to its route, or to none" {
    assert resolve<Page>("/chats/7") == .Some(Page.Chat { id: 7 })
    assert resolve<Page>("/chats/7/") == .Some(Page.Chat { id: 7 })
    assert resolve<Page>("/chats/007") == .Some(Page.Chat { id: 7 })
    assert resolve<Page>("/chats/seven") == .None
    assert resolve<Page>("/chats/-1") == .None
    assert resolve<Page>("/find?q=x&page=3#top") == .Some(Page.Find { q: "x", page: 3 })
    assert resolve<Page>("/find?page=x") == .Some(Page.Find { q: "", page: 1 })
    assert resolve<Page>("/settings/nope") == .None
    assert resolve<Page>("/nowhere") == .Some(Page.Missing)
    assert resolve<Page>("/chats/%zz") == .None
    assert resolve<Page>("/files/a/../../etc/passwd") == .None
    assert resolve<Page>("chats/7") == .None
    assert resolve<Page>("") == .Some(Page.Home)
}

test "a route whose address does not name it fails the round trip" {
    assert !round_trips(Page.File { path: "a/../b" })
}
```

`route/history_tests.blood`

```blood
namespace route

priv fn free(_from: Page, _to: Page) -> Guard<Page> { Guard.Pass }

test "push goes on, back and forward move among what is kept" {
    let h = History.new(Page.Home)
    assert h.now() == Page.Home && !h.can_back() && !h.can_forward() && h.len() == 1
    assert !h.back() && !h.forward()
    assert h.push(Page.Chat { id: 1 }) && h.push(Page.Chat { id: 2 })
    assert h.now() == Page.Chat { id: 2 } && h.len() == 3 && h.can_back() && !h.can_forward()
    assert h.back() && h.now() == Page.Chat { id: 1 } && h.can_forward()
    assert h.forward() && h.now() == Page.Chat { id: 2 } && !h.forward()
    assert h.back() && h.back() && !h.back() && h.now() == Page.Home
}

test "a push drops what forward led to, and the same route is no move" {
    let h = History.new(Page.Home)
    h.push(Page.Chat { id: 1 })
    h.push(Page.Chat { id: 2 })
    h.back()
    assert !h.push(Page.Chat { id: 1 }) && h.len() == 3 && h.can_forward()
    assert h.push(Page.Chat { id: 3 }) && h.len() == 3 && !h.can_forward()
    assert h.trail() == [Page.Home, Page.Chat { id: 1 }, Page.Chat { id: 3 }]
}

test "replace changes where it is and nothing else" {
    let h = History.new(Page.Home)
    h.push(Page.Chat { id: 1 })
    h.push(Page.Chat { id: 2 })
    h.back()
    h.replace(Page.Chat { id: 9 })
    assert h.now() == Page.Chat { id: 9 } && h.len() == 3
    assert h.forward() && h.now() == Page.Chat { id: 2 }
    assert h.back() && h.back() && h.now() == Page.Home
}

test "the trail is home to here" {
    let h = History.new(Page.Home)
    assert h.trail() == [Page.Home]
    h.push(Page.Chat { id: 1 })
    h.push(Page.Chat { id: 2 })
    h.back()
    assert h.trail() == [Page.Home, Page.Chat { id: 1 }]
}

test "reset goes home and keeps nothing else" {
    let h = History.new(Page.Home)
    assert !h.reset()
    h.push(Page.Chat { id: 1 })
    h.push(Page.Chat { id: 2 })
    h.back()
    assert h.reset() && h.now() == Page.Home && h.len() == 1 && !h.can_forward() && !h.can_back()
    h.push(Page.Chat { id: 1 })
    h.back()
    assert h.reset() && h.len() == 1
}

test "a bounded history drops its oldest route after home" {
    let h = History.bounded(Page.Home, 3)
    for id in 1..=5 { h.push(Page.Chat { id }) }
    assert h.len() == 3 && h.trail() == [Page.Home, Page.Chat { id: 4 }, Page.Chat { id: 5 }]
    assert h.back() && h.back() && !h.back() && h.now() == Page.Home
    let tight = History.bounded(Page.Home, 0)
    tight.push(Page.Chat { id: 1 })
    tight.push(Page.Chat { id: 2 })
    assert tight.trail() == [Page.Home, Page.Chat { id: 2 }]
    let wide = History.new(Page.Home)
    for id in 1..=200 { wide.push(Page.Chat { id }) }
    assert wide.len() == HISTORY_CAP && wide.now() == Page.Chat { id: 200 } && wide.trail()[0] == Page.Home
}

test "back_to stops at the nearest route kept, and drops what it left" {
    let h = History.new(Page.Home)
    h.push(Page.Settings { tab: Tab.General })
    h.push(Page.Settings { tab: Tab.Keys })
    h.push(Page.Chat { id: 1 })
    assert h.back_to { p => p is Page.Settings { .. } } && h.now() == Page.Settings { tab: Tab.Keys } && h.len() == 3
    assert !h.back_to { p => p is Page.Settings { .. } }
    assert h.back_to { p => p is Page.Missing } && h.now() == Page.Home && h.len() == 1
    assert !h.back_to { _p => false }
}

/// A sample app's guard: settings need a sign-in, and the missing page is never gone to.
priv fn gate(signed_in: bool, to: Page) -> Guard<Page> {
    if to is Page.Settings { .. } && !signed_in { Guard.Redirect { to: Page.Find { q: "sign in", page: 1 } } } else if to is Page.Missing { Guard.Refuse } else { Guard.Pass }
}

test "a guard lets through, redirects or refuses" {
    let signed_in = false
    let h = History.new(Page.Home)
    assert h.go(Page.Chat { id: 1 }) { (_from: Page, to: Page) -> Guard<Page> => gate(signed_in, to) } == Went.Moved
    assert h.go(Page.Chat { id: 1 }) { (_from: Page, to: Page) -> Guard<Page> => gate(signed_in, to) } == Went.Same
    assert h.go(Page.Missing) { (_from: Page, to: Page) -> Guard<Page> => gate(signed_in, to) } == Went.Refused && h.now() == Page.Chat { id: 1 }
    assert h.go(Page.Settings { tab: Tab.Keys }) { (_from: Page, to: Page) -> Guard<Page> => gate(signed_in, to) } == Went.Redirected && h.now() == Page.Find { q: "sign in", page: 1 }
    assert h.go(Page.Settings { tab: Tab.Keys }) { (_from: Page, to: Page) -> Guard<Page> => gate(signed_in, to) } == Went.Same
    assert h.admit(Page.Settings { tab: Tab.Keys }) { (_from: Page, to: Page) -> Guard<Page> => gate(signed_in, to) } == .Some(Page.Find { q: "sign in", page: 1 })
    assert h.admit(Page.Missing) { (_from: Page, to: Page) -> Guard<Page> => gate(signed_in, to) } == .None
    assert h.admit(Page.Home) { (_from: Page, to: Page) -> Guard<Page> => gate(signed_in, to) } == .Some(Page.Home) && h.len() == 3
    signed_in = true
    assert h.go(Page.Settings { tab: Tab.Keys }) { (_from: Page, to: Page) -> Guard<Page> => gate(signed_in, to) } == Went.Moved
    // A function that captures nothing is a guard too.
    assert h.go(Page.Missing, free) == Went.Moved
}

test "a guard sees where it is and where it would go" {
    let h = History.new(Page.Home)
    h.push(Page.Chat { id: 1 })
    let seen: Vec<(Page, Page)> = []
    let went = h.go(Page.Chat { id: 2 }) { (from: Page, to: Page) -> Guard<Page> =>
        seen.push((from.clone(), to.clone()))
        Guard.Pass
    }
    assert went == Went.Moved && seen == [(Page.Chat { id: 1 }, Page.Chat { id: 2 })]
}

test "a redirect is guarded again, and a loop of them is refused" {
    let h = History.new(Page.Home)
    let asked: u64 = 0
    let chain = h.go(Page.Chat { id: 1 }) { (_from: Page, to: Page) -> Guard<Page> =>
        asked += 1
        if to is Page.Chat { id } && id < 3 { Guard.Redirect { to: Page.Chat { id: id + 1 } } } else { Guard.Pass }
    }
    assert chain == Went.Redirected && h.now() == Page.Chat { id: 3 } && asked == 3
    let turns: u64 = 0
    let looped = h.go(Page.Chat { id: 10 }) { (_from: Page, to: Page) -> Guard<Page> =>
        turns += 1
        if to is Page.Chat { id } { Guard.Redirect { to: Page.Chat { id: id + 1 } } } else { Guard.Pass }
    }
    assert looped == Went.Refused && h.now() == Page.Chat { id: 3 } && turns == REDIRECTS_MAX + 1
}

test "open goes to the route an address names" {
    let h = History.new(Page.Home)
    assert h.open("/chats/7?x=1") && h.now() == Page.Chat { id: 7 }
    assert !h.open("/chats/7")
    assert !h.open("/chats/x") && !h.open("/%zz") && h.now() == Page.Chat { id: 7 }
    assert h.open("/nowhere") && h.now() == Page.Missing
}

test "a held route lands when asked, and any other navigation lets go of it" {
    let h = History.new(Page.Home)
    assert h.held() == .None && !h.land()
    h.hold(Page.Chat { id: 1 })
    assert h.held() == .Some(Page.Chat { id: 1 }) && h.now() == Page.Home
    assert h.land() && h.now() == Page.Chat { id: 1 } && h.held() == .None && !h.land()
    // The later of two wins: the first one's data coming late lands nothing.
    h.hold(Page.Chat { id: 2 })
    h.hold(Page.Chat { id: 3 })
    assert h.land() && h.now() == Page.Chat { id: 3 }
    h.hold(Page.Chat { id: 4 })
    h.push(Page.Home)
    assert h.held() == .None && !h.land() && h.now() == Page.Home
    h.hold(Page.Chat { id: 5 })
    h.back()
    assert !h.land()
    h.hold(Page.Chat { id: 3 })
    assert !h.land() && h.held() == .None
    h.hold(Page.Chat { id: 6 })
    h.reset()
    assert !h.land()
}

// How a guard and data that is still coming meet, with no package for the data named here: the
// guard is the app's closure, so it reads the app's own state (a flow.Resource's phase in an app
// that has one). A route whose data is not in is held; the app lands it when the data comes.
@derive(Eq, Copy)
priv enum Data { Pending, Ready, Failed }

test "a guard reads the app's own state, and a held route waits for its data" {
    let h = History.new(Page.Home)
    let data = Data.Pending
    let to = Page.Chat { id: 7 }
    // The click: admitted, but its data is not in, so it is held rather than gone to.
    let admitted = h.admit(to.clone()) { (_from: Page, _to: Page) -> Guard<Page> => if data == Data.Failed { Guard.Refuse } else { Guard.Pass } }
    if admitted is .Some(r) {
        if data == Data.Ready { h.push(r) } else { h.hold(r) }
    }
    assert h.now() == Page.Home && h.held() == .Some(Page.Chat { id: 7 })
    // The data comes: the app lands what is held.
    data = Data.Ready
    assert h.land() && h.now() == Page.Chat { id: 7 }
}

// The app's panels as a history (the shape Final's overlays take): home is "nothing open", a
// level is a push, Escape is back, and a message a panel does not keep closes down to the
// nearest panel that keeps it.
@derive(Eq, Show, Copy)
priv enum Panel { None, Folders, Where { for_bot: bool }, Machines, Models { all: bool } }

@derive(Eq, Copy)
priv enum Said { MenuStep, BotFolder, Look, Typed, ModelsAll }

priv fn keeps(p: Panel, said: Said) -> bool {
    match p {
        Panel.None => true,
        Panel.Folders => said == Said.MenuStep || said == Said.BotFolder,
        Panel.Where { .. } => said == Said.MenuStep || said == Said.Look,
        Panel.Machines => said == Said.MenuStep || said == Said.Look,
        Panel.Models { .. } => said == Said.MenuStep || said == Said.ModelsAll,
    }
}

test "panels are a history whose home is nothing open" {
    let panels = History.new(Panel.None)
    panels.push(Panel.Folders)
    panels.push(Panel.Where { for_bot: true })
    panels.push(Panel.Machines)
    // Outermost first, for the layers; home is not a layer.
    assert panels.trail() == [Panel.None, Panel.Folders, Panel.Where { for_bot: true }, Panel.Machines]
    // A step in the list keeps every level.
    assert !panels.back_to { p => keeps(p, Said.MenuStep) }
    // Escape closes one level.
    assert panels.back() && panels.now() == Panel.Where { for_bot: true }
    // A message only the folders keep closes the level over them, and nothing comes back.
    assert panels.back_to { p => keeps(p, Said.BotFolder) } && panels.now() == Panel.Folders && panels.len() == 2 && !panels.can_forward()
    // A message no panel keeps closes them all.
    assert panels.back_to { p => keeps(p, Said.Typed) } && panels.now() == Panel.None && panels.len() == 1
    // A toggle inside a panel replaces it.
    panels.push(Panel.Models { all: false })
    panels.replace(Panel.Models { all: true })
    assert panels.trail() == [Panel.None, Panel.Models { all: true }]
    assert panels.reset() && panels.now() == Panel.None
}
```

`route/readme_tests.blood`

```blood
namespace route

// The README's sample, compiled and run.

@derive(Eq, Show)
priv enum Screen {
    Inbox
    Thread { id: u64 }
    Search { q: str }
    Login
}

priv fn screens() -> Vec<Pattern> {
    let out: Vec<Pattern> = []
    for text in ["/", "/threads/:id", "/search", "/login"] {
        if Pattern.new(text) is .Some(p) { out.push(p) }
    }
    out
}

impl Route for Screen {
    fn path(r: Screen) -> str {
        match r {
            Screen.Inbox => "/",
            Screen.Thread { id } => "/threads/$id",
            Screen.Search { q } => href("/search", Search.new().with("q", q)),
            Screen.Login => "/login",
        }
    }

    fn parse(at: Location) -> Option<Screen> {
        let m = pick(screens(), at.path)?
        match m.index {
            0 => .Some(Screen.Inbox),
            1 => .Some(Screen.Thread { id: m.params.u64("id")? }),
            2 => .Some(Screen.Search { q: at.search.get("q") ?? "" }),
            3 => .Some(Screen.Login),
            _ => .None,
        }
    }
}

/// The app's rule for who may go where: a thread needs a sign-in.
priv fn guard(signed_in: bool, to: Screen) -> Guard<Screen> {
    if !signed_in && to is Screen.Thread { .. } { Guard.Redirect { to: Screen.Login } } else { Guard.Pass }
}

test "the README's walk" {
    let h = History.new(Screen.Inbox)
    // A link: an address in, a typed route out.
    assert h.open("/search?q=blood%20lang") && h.now() == Screen.Search { q: "blood lang" }
    assert !h.open("/threads/not-a-number") && !h.open("/a/../b")
    // A guarded move, signed out: redirected.
    let went = h.go(Screen.Thread { id: 7 }) { (_from: Screen, to: Screen) -> Guard<Screen> => guard(false, to) }
    assert went == Went.Redirected && h.now() == Screen.Login
    // Signed in: moved. Back and forward walk what is kept.
    let again = h.go(Screen.Thread { id: 7 }) { (_from: Screen, to: Screen) -> Guard<Screen> => guard(true, to) }
    assert again == Went.Moved && Route.path<Screen>(h.now()) == "/threads/7"
    assert h.back() && h.now() == Screen.Login && h.forward() && h.now() == Screen.Thread { id: 7 }
    // Every route's address names it again.
    assert round_trips(Screen.Search { q: "a&b = c/d" }) && round_trips(Screen.Thread { id: 0 })
    assert h.reset() && h.now() == Screen.Inbox && !h.can_back()
}
```

## 4. route in Final (F1): the panels are a `History`

The question was whether the overlays' booleans (`foldering`, `choosing`, `picking`, `placing`,
`naming`, `branching`, `weighing`, `arranging`, the tidy and settings reviews, `timing`,
`kidding`, the agents' and phones' panels, the peek) fit `route.History<Panel>` or need a plain
stack beside it. They fit, with four rules, proved by test 14 on a model of the ladder:

1. **Home is `Panel.None`.** `App.panels = route.History.new(Panel.None)`. Nothing open is the
   home route, so "is anything open" is `a.panels.can_back()`, and the innermost panel is
   `a.panels.now()`.
2. **A level is a push.** The folders list opening the project list for a bot, and that opening
   the machines, is `push(Panel.Where { for_bot: true, .. })` then `push(Panel.Machines)`.
   `App.layers` is `a.panels.trail()` without its first element, outermost first, which is the
   order `prim.dismiss` wants. Escape is `a.panels.back()`: one level.
3. **The ladder is `back_to`.** At the top of `update`, in place of the fifteen `if`s:
   `let _ = a.panels.back_to { p => p.keeps(msg) }`, with `Panel.None => true`. It closes down
   to the nearest panel that keeps the message and drops what it left, so nothing comes back on
   a later Forward (panels never go forward; `back_to` truncates for that reason).
4. **A toggle inside a panel is `replace`** (`Models { all: false }` to `Models { all: true }`,
   `Settings { sure }`), and a panel that opens in another's place is `reset()` then `push`.

What does not go in `panels`: the @ and / list and the image viewer, which `App.layers` appends
after the panels as today (the viewer is modal and has its own keys; the @ list belongs to the
draft). `History`'s bound never bites: the deepest chain is four.

Why not a `Vec<Panel>`: it would need the same `trail`, `back`, `back_to`, `replace` and
`reset`, written again without tests. The only part of `History` the panels do not use is
`forward`, which costs nothing.

One caution for F: `push` of a route equal to the current one is no move (it returns false).
A panel "opened again" while open therefore stays as it is, which is today's behaviour for every
overlay but a toggle; a toggle is `if a.panels.now() == p { back } else { push }`.

## 5. snap: the API, its honest form and its limits

`snap` depends on `ui`, `html` and `route` (and through them `std`). No `flow`, `prim`, kit or
app. Its namespace is `snap`; its files are flat in `pkg/snap`.

### 5.1 What it is, and whether that is the most useful honest form

PLAN's finding stands, and was checked against what `ui` 0.0.24 gives: **SSR and SSG here are a
static snapshot of one frame of the same draw function, with no hydration.** `ui` lays out and
paints by its own engine; there is no DOM behind a view, no component a browser could "resume",
and no event wiring that could be attached to markup. The three forms that are real:

| Need | What to use | What you get |
| --- | --- | --- |
| The app, interactive, in a browser | `ui.web` (Blood's own) | the real app on a canvas; not `snap`'s business |
| A page a crawler, a README, a docs site or an email can show | `snap.page`, `snap.site` | static HTML and inline SVG of one frame; text is real text |
| A server answering a request with the current state | `snap.fragment` or `snap.page` in the handler | the same static HTML, made per request |

So "SSR" is `fragment` called on a server and "SSG" is `site` called at build time; both are
the same function of (state, size, theme). That is less than Solid's SSR, and the README says so
in its first lines. What makes it more than a screenshot: the text is selectable, searchable,
translatable and read by a screen reader; it is small (about 150 bytes a text run); it needs no
GPU, no window and no font files to make; and it is deterministic (test 66), so a page can be a
golden file.

A form that was considered and refused: emitting semantic HTML (`<button>`, `<nav>`, flex
layout) from the view tree. It would lay out again by the browser's rules and no longer be the
frame `ui` drew, which is the one thing this package can promise.

### 5.2 Signatures

```blood
pub const SANS: str = "system-ui, -apple-system, 'Segoe UI', Roboto, sans-serif"
pub const MONO: str = "ui-monospace, Menlo, Consolas, 'DejaVu Sans Mono', monospace"
pub struct Image { id: u32, src: str, alt: str = "" }
pub struct Icon { name: str, path: str, view: f32 = 24.0 }
pub struct Face { slot: u8, family: str, weight: u64 = 400 }
pub struct Options
pub fn mono_text() -> ui.OutlineText { ui.OutlineText { advance: 7.8, line: 16.0, ascent: 12.0, cap: 9.0 } }
pub fn still<S, Msg: std.Storable>(state: S, w: f32, h: f32, text: ui.OutlineText, draw: |S, mut ui.View<Msg>| -> () from { draw }) -> ui.Scene<Msg>
pub fn fragment<Msg>(scene: ui.Scene<Msg>, options: Options) -> html.Html
pub fn audit<Msg>(scene: ui.Scene<Msg>, options: Options) -> Vec<str>
pub fn page<Msg>(scene: ui.Scene<Msg>, options: Options) -> html.Html
pub fn page_pair<Msg>(dark: ui.Scene<Msg>, light: ui.Scene<Msg>, options: Options) -> html.Html
pub struct Unplaced { path: str }
pub fn file_of(dir: str, href: str) -> Option<str>
pub fn site<R: route.Route>(routes: [R], dir: str, render: R -> html.Html) -> Vec<str> needs { std.sys.Fs } fails { std.sys.IoError, Unplaced }
```

The typical call, compiled as test 77:

```blood
let scene = snap.still(state, 800.0, 600.0, snap.mono_text(), draw)
let html = snap.page(scene, snap.Options { title: "Docs", theme: ui.tokens.Theme.Light, font: snap.MONO, crop: true })
```

### 5.3 How a frame becomes a page

`written` encodes the scene exactly as a window's renderer would (`ui.engine.FrameBuffers`,
`ui.engine.encode_gpu(decl, shown, theme, mut fb)`) and writes each instance as one absolutely
placed element inside one `<div class="snap">` of the viewport's size. Nothing is laid out
again.

**Order.** The GPU's contract (ui's `gpu/abi.blood`): the base layer, then the overlay layer;
in each, ascending 8-bit draw band; in a band, boxes, triangles, images, strokes, icons, text.
`snap` computes one sort key per instance (`key_of`: 256 for the overlay plus the band) and
writes the keys in ascending order, each key's kinds in that order. Later in the document is
later painted, so no `z-index` is written at all.

| In the frame | On the page | Notes |
| --- | --- | --- |
| box (`QuadInst`, plain) | `<div class="b">` with `background` | premultiplied linear ink to sRGB; opaque as `#rrggbb`, else `rgba()` |
| radius | `border-radius`, one value or four (tl tr br bl) | |
| border | `box-shadow: inset 0 0 0 <w>px <ink>` | inside the box, as ui's border is; takes no room |
| drop shadow | `box-shadow: 0 <dy>px <2 x sigma>px <spread>px rgba(0,0,0,a)` | CSS blur is about twice a Gaussian's sigma |
| gradient | `linear-gradient(to bottom or to right, from, to)` | its inner rim is not drawn (audit); test 60 |
| glow | `radial-gradient(closest-side, ink, transparent)` | an approximation (audit) |
| glass, custom material | its flat fill | audit |
| vibrancy | nothing | audit |
| frost flag | the box without the blur | audit |
| a field's caret and selection | nothing | of the moment, not of the page |
| opacity | already in every ink | ui multiplies a subtree's opacity into fills, borders and text |
| triangle | `<polygon>` in the shared `<svg class="v">` | a shaded one in its first corner's ink (audit) |
| stroke: line, quadratic, arc | `<path>` `M..L`, `M..Q`, `M..A` | a full turn is two arcs; round caps kept |
| a slice of a stroke (`sliced`, `pulse`, `ring`) | `pathLength="1"` with one dash | the feather of a pulse is not drawn |
| dashes | `stroke-dasharray` from the period and duty | |
| image | `<img>` when `Options.images` has its id, else a labelled empty place | a part of an image (uv) is drawn whole (audit) |
| icon | inline `<svg>` with the path from `Options.icons`, in the run's ink; else a labelled empty place | emoji icons are text |
| text run | `<div class="t fN">` at the run's rect, its size and ink | escaped by `html` |
| clip | `<div class="c">` wrapper, `overflow:hidden`, its radii; children placed from its corner | neighbours under one clip share one wrapper |

**Strokes and triangles** share an `<svg>` as large as the viewport, `aria-hidden`,
`pointer-events:none`; consecutive shapes go in one.

**Text and fonts.** A run that is one line gets `line-height` equal to its rect's height, so it
is centred as the frame centred it; a run `ui.engine.text_run_is_wrapped` calls wrapped gets
`white-space:pre-wrap`, its box's width and `Options.line` (1.23, ui's default pitch). Faces:
`f0` regular, `f1` 500, `f2` 600, `f3` 700, `f4` mono, `f5` 300, `f6` tabular mono; a face
the app registered (`ui.FACE_USER` and up) is `uN` when `Options.faces` names its font list,
else the page's font and a line of the audit. The honest limit: **the boxes were measured by the
text system the scene was stepped with, and the browser sets the text in its own font.** With
`ui.OutlineText {}` (0.54 em a character) and a proportional web font, text is close and never
exact; boxes sized to text can be a little wide or narrow. Two ways to make it exact, both
documented: step with `snap.mono_text()` and set the page in `snap.MONO` (0.6 em a character,
which every listed face has; test 65), or implement `ui.engine.TextSystem` over your web font's
metrics and step with that.

**Dark and light.** A scene's colours are what `draw` asked for; the theme only inks what has
no colour of its own. So `Options.theme` is passed to the encoder and declared as the
document's `color-scheme`, and an app with two palettes draws twice: `page_pair(dark, light,
options)` puts both in one document and `prefers-color-scheme` shows one, hiding the other
with `display:none` (so a screen reader reads one).

**Accessibility of the page.** What it has: `<!DOCTYPE html>`, `lang`, `<meta charset>`, a
viewport meta, a `<title>`, one `<main>`, real text in paint order (top to bottom within a
band), `role="img"` with a label on every icon and image, `alt` from `Options.images`, shapes
hidden from the tree, and text that scales with the browser's zoom. What it does not have:
headings, landmarks, lists, buttons or links. Every text is a `<div>`; a button's label is text
that does nothing. Reading order is paint order, which follows the tree but puts every box
before every text of the same band. This is stated in the README; a page that must be navigable
needs real HTML, written with `html`.

**Very large pages.** The page is the viewport, not the content: what lies wholly outside the
viewport is not written (boxes, images, icons, text; `outside`), exactly as a window would not
show it, and a scroll view's rows outside it are not in the frame at all. To get a whole long
page, step the scene as tall as its content, or taller with `crop: true`, which cuts the page
at the lowest thing painted. Size is linear: about 150 bytes a text run, 110 a box (test 68:
2000 rows under 320 KB; the same view at 300 points under 8 KB). There is no cap: a caller who
snapshots a million rows gets a large file, and the README says to page instead.

**Safety of what is written.** Three kinds of text reach the page. (a) What the app drew
(words, labels, alt text, the title, the language) goes through `html.Buffer.text`, `attr` or
`element`, which escape it. (b) What `snap` makes (numbers, colours, fixed names) is written
with `raw_trusted`, because `html` refuses a `style` attribute by name and refuses `open`
inside `<svg>`; css.blood is the only place such text is made, and it is digits, a dot, a
minus, `#`, `rgba(,)` and fixed words. (c) Options a caller passes that land in CSS or SVG are
checked by a whitelist before use: a font list (`font_safe`), icon path data (`path_safe`);
an image address must pass `html.is_safe_url` and is written with `attr_url`. One that fails is
not written and the fallback is used (tests 49, 50, 56). The page holds no script.

### 5.4 PLAN's open list, answered

| Question | Answer | Test |
| --- | --- | --- |
| strokes | in `fb.strokes`; lines, curves, arcs, slices, dashes as SVG paths | 51, 52 |
| borders | `QuadInst.border.x` and `second_ink`; inset box-shadow | 46 |
| icons | `fb.icons` holds the name; shape from `Options.icons`, else a labelled place | 54, 55 |
| images | `fb.images` holds the id; address from `Options.images`, else a labelled place | 54, 55 |
| clips | `fb.clips` by slot, or inline; wrapper divs with radii | 57 |
| opacity | multiplied into every ink by ui before the buffers | 46, 47 |
| overlays' order | overlay flag and band in each instance; written in the GPU's order | 58, 53 |
| fonts | faces as classes; exact only with matching metrics | 48, 49, 50, 64, 65 |
| dark and light | `Options.theme`, `page_pair` | 61, 62 |
| accessibility | document skeleton, real text, labelled images; no roles | 42, 54 |
| very large pages | the viewport bounds the page; linear size; `crop` | 63, 68 |
| file names from paths | `file_of`; property test that none leaves the folder | 69 to 75 |

### 5.5 File names: a path never leaves the output folder

`file_of(dir, href)` is the only place an address becomes a file name, and `site` writes only
what it returns. It refuses in two layers:

1. `route.Location.parse(href)`: no dot segment (plain or encoded), no bad escape, no control
   character, must start with "/".
2. Each decoded segment must be able to name a folder (`folder_name`): no "/" (a decoded
   "%2F"), no backslash, no colon (a drive or a stream on Windows), no leading dot (no hidden
   file, and "." and ".." again), at most 255 bytes.

The file is `<dir>/<seg>/.../index.html`, so "/" is `<dir>/index.html` and every page has a
clean address on any static host. Search params and the hash name no file. `site` computes
every file before writing one; a route that cannot be placed, or two routes of one file, fail
the whole site with `Unplaced { path }` and nothing is written (tests 74, 75). It makes
folders as needed, replaces a file already there and removes nothing: an old page of a route
that no longer exists stays until the caller clears the folder. It does not follow or check
symbolic links inside `dir`: the folder is the caller's.

## 6. snap: the code

`pkg/snap/package.blood`:

```blood
Package {
    name: "snap"
    version: "0.1.0"
    deps: [Dep { name: "route", source: .Path { path: "../route" } }, Dep { name: "ui", source: .Blood, allow_ffi: true, allow_callbacks: ["blood_ui_live_relayout_cb"] }, Dep { name: "html", source: .Blood }]
}
```

(How a sibling package is named as a dependency is direction E's and W0's convention; use
whatever `pkg/prim` uses for `edit` or `flow` in this tree. The form above is what compiled in
the scratch workspace.) Three source files and three test files, flat. Delete W0's placeholder
`pkg/snap/snap.blood` and `pkg/route/route.blood` contents in favour of these.

`snap/css.blood`

```blood
namespace snap

// Numbers and colours as CSS text. Every value written here is made of digits, a dot, a minus,
// a hash and the letters of "rgba" and of hex, so it is safe wherever it lands.

/// Appends a length or a ratio with at most two decimals and no trailing zeros: 10, 0.5, -3.25.
/// What is not a number at all (NaN, an infinity) is written as 0.
priv fn num(mut s: str, x: f32) {
    if !std.f32.is_finite(x) {
        s.push("0")
        return
    }
    let v: i64 = std.f32.round(x * 100.0).to_i64()
    if v < 0 {
        s.push("-")
        v = 0 - v
    }
    std.text.push_i64(mut s, v / 100)
    let frac = v % 100
    if frac == 0 { return }
    s.push(".")
    std.text.push_i64(mut s, frac / 10)
    if frac % 10 != 0 { std.text.push_i64(mut s, frac % 10) }
}

/// Appends a property in points, as CSS pixels: "left:10px;".
priv fn px(mut s: str, name: str, x: f32) {
    s.push(name)
    s.push(":")
    num(mut s, x)
    s.push("px;")
}

priv fn hex2(mut s: str, v: u8) {
    let digits = "0123456789abcdef"
    let (hi, lo) = ((v / 16u8).to_u64(), (v % 16u8).to_u64())
    s.push(digits[hi..hi + 1])
    s.push(digits[lo..lo + 1])
}

/// Appends an sRGB colour: "#rrggbb" when opaque, else "rgba(r,g,b,a)".
priv fn rgba(mut s: str, r: u8, g: u8, b: u8, a: f32) {
    if a >= 0.999 {
        s.push("#")
        hex2(mut s, r)
        hex2(mut s, g)
        hex2(mut s, b)
        return
    }
    s.push("rgba(${r},${g},${b},")
    num(mut s, a)
    s.push(")")
}

/// Appends the colour of a premultiplied linear ink, as the frame's buffers hold fills and inks.
priv fn ink(mut s: str, v: simd<f16, 4>) {
    let c = std.simd.f16x4.to_array(v)
    let a = c[3].to_f32()
    if !(a > 0.0) {
        s.push("transparent")
        return
    }
    rgba(mut s, ui.linear_to_srgb_u8(c[0].to_f32() / a), ui.linear_to_srgb_u8(c[1].to_f32() / a), ui.linear_to_srgb_u8(c[2].to_f32() / a), a)
}

/// Whether text is safe as a CSS font list: letters, digits, spaces, commas, hyphens,
/// underscores and single quotes only.
priv fn font_safe(text: str) -> bool {
    if text.is_empty() { return false }
    for i in 0..text.len() {
        let b = text.byte(i)
        let ok = (b >= 'a' && b <= 'z') || (b >= 'A' && b <= 'Z') || (b >= '0' && b <= '9') || b == ' ' || b == ',' || b == '-' || b == '_' || b == '\''
        if !ok { return false }
    }
    true
}

/// Whether text is SVG path data and nothing else: commands, digits, signs, dots, commas, spaces.
priv fn path_safe(text: str) -> bool {
    if text.is_empty() { return false }
    let commands = "MmLlHhVvCcSsQqTtAaZzEe"
    for i in 0..text.len() {
        let b = text.byte(i)
        let ok = (b >= '0' && b <= '9') || b == ' ' || b == ',' || b == '.' || b == '-' || b == '+' || commands.contains(text[i..i + 1])
        if !ok { return false }
    }
    true
}
```

`snap/page.blood`

```blood
namespace snap

// One frame of a ui scene as static HTML. The frame's own paint buffers (ui.engine.FrameBuffers,
// what the GPU would be handed) are read and written out in the order the GPU draws them: the
// base layer then the overlay layer, each by ascending draw band, and within a band boxes,
// triangles, images, strokes, icons, text. Nothing is laid out again and no script is written:
// every element is placed where the frame put it.

/// A font list for the page's text: the system's own sans.
pub const SANS: str = "system-ui, -apple-system, 'Segoe UI', Roboto, sans-serif"

/// A font list of fixed-width faces whose characters are 0.6 em wide, which `mono_text` measures as.
pub const MONO: str = "ui-monospace, Menlo, Consolas, 'DejaVu Sans Mono', monospace"

/// Where an uploaded image (`ui.ImageId`, by its number) is found on the page, and what it shows.
pub struct Image { id: u32, src: str, alt: str = "" }

/// An icon's shape, by the name the view gave `v.icon`: SVG path data in a square `view` units
/// wide, filled with the icon's ink.
pub struct Icon { name: str, path: str, view: f32 = 24.0 }

/// The CSS font list of a face the app registered (`ui.FACE_USER` and up), and its weight.
pub struct Face { slot: u8, family: str, weight: u64 = 400 }

/// What a page needs that a frame does not hold.
pub struct Options {
    /// The document's title.
    title: str = ""
    /// The document's language, as a BCP 47 tag.
    lang: str = "en"
    /// The theme the frame is encoded with (text and borders with no ink of their own), and the
    /// colour scheme the document declares.
    theme: ui.tokens.Theme = ui.tokens.Theme.Dark
    /// The CSS font list of the built-in sans faces.
    font: str = SANS
    /// The CSS font list of the built-in fixed-width faces.
    mono: str = MONO
    /// The line height of text that wraps, as a multiple of its size.
    line: f32 = 1.23
    /// Cut the page's height to the lowest thing painted, for a scene stepped taller than its content.
    crop: bool = false
    images: Vec<Image> = []
    icons: Vec<Icon> = []
    faces: Vec<Face> = []
}

/// Fixed metrics that a page set in `MONO` matches: every character 0.6 em wide. Step the scene
/// with it (`scene.step_outline_with(state, mut shell, snap.mono_text(), draw)`) and give the page
/// `font: snap.MONO`, and its text fits the boxes laid out for it.
pub fn mono_text() -> ui.OutlineText { ui.OutlineText { advance: 7.8, line: 16.0, ascent: 12.0, cap: 9.0 } }

/// A scene `w` by `h` points with `draw` run twice on `state` (the second frame is the settled
/// one), measured by `text`: what `page` and `fragment` take.
pub fn still<S, Msg: std.Storable>(state: S, w: f32, h: f32, text: ui.OutlineText, draw: |S, mut ui.View<Msg>| -> () from { draw }) -> ui.Scene<Msg> {
    let scene = ui.Scene.new<Msg>(w, h)
    let shell = ui.Window.headless(ui.tokens.Theme.Dark)
    let _ = scene.step_outline_with(state, mut shell, text, draw)
    let _ = scene.step_outline_with(state, mut shell, text, draw)
    scene
}

/// A clip a painted thing lies under: none, or a rectangle with its corner radii.
@derive(Copy)
priv struct Clip { on: bool = false, x: f32 = 0.0, y: f32 = 0.0, w: f32 = 0.0, h: f32 = 0.0, tl: f32 = 0.0, tr: f32 = 0.0, br: f32 = 0.0, bl: f32 = 0.0 }

priv fn same(a: Clip, b: Clip) -> bool {
    a.on == b.on && a.x == b.x && a.y == b.y && a.w == b.w && a.h == b.h && a.tl == b.tl && a.tr == b.tr && a.br == b.br && a.bl == b.bl
}

/// A clip that hides everything under it: one with no area.
priv fn hides(c: Clip) -> bool { c.on && (!(c.w > 0.0) || !(c.h > 0.0)) }

/// The clip a rectangle written inline is: all zeros is none.
priv fn clip_inline(v: simd<f32, 4>) -> Clip {
    let a = std.simd.f32x4.to_array(v)
    if a[0] == 0.0 && a[1] == 0.0 && a[2] == 0.0 && a[3] == 0.0 { return Clip {} }
    Clip { on: true, x: a[0], y: a[1], w: a[2], h: a[3] }
}

/// The clip in a slot of the frame's clip table; a slot that is not there hides what names it.
priv fn clip_slot(fb: ui.engine.FrameBuffers, slot: u32) -> Clip {
    if slot == ui.engine.NO_CLIP { return Clip {} }
    if slot.to_u64() >= fb.clips.len() { return Clip { on: true } }
    let c = fb.clips[slot.to_u64()]
    let at = std.simd.f32x4.to_array(c.rect)
    let r = std.simd.f32x4.to_array(c.radii)
    if at[0] == 0.0 && at[1] == 0.0 && at[2] == 0.0 && at[3] == 0.0 { return Clip {} }
    Clip { on: true, x: at[0], y: at[1], w: at[2], h: at[3], tl: r[0], tr: r[1], br: r[2], bl: r[3] }
}

/// What is being written: the page so far, the clip wrapper and SVG group that are open, the
/// lowest point painted, and what could not be shown as it is.
priv struct Out {
    b: html.Buffer
    clip: Clip = Clip {}
    svg: bool = false
    vw: f32
    vh: f32
    foot: f32 = 0.0
    notes: Vec<str> = []
}

priv fn note(mut o: Out, text: str) {
    if !o.notes.contains(text) { o.notes.push(text.clone()) }
}

/// Closes the SVG group and the clip wrapper that are open.
priv fn leave(mut o: Out) {
    if o.svg {
        o.b.raw_trusted("</svg>")
        o.svg = false
    }
    if o.clip.on {
        o.b.raw_trusted("</div>")
        o.clip = Clip {}
    }
}

/// Makes `c` the clip the next thing is written under: its wrapper is opened unless it already
/// is, so things in a row under one clip share one wrapper. `svg` says the next thing is a shape.
priv fn enter(mut o: Out, c: Clip, svg: bool) {
    if !same(o.clip, c) { leave(mut o) }
    if o.svg && !svg {
        o.b.raw_trusted("</svg>")
        o.svg = false
    }
    if c.on && !o.clip.on {
        let st = ""
        px(mut st, "left", c.x)
        px(mut st, "top", c.y)
        px(mut st, "width", c.w)
        px(mut st, "height", c.h)
        radii(mut st, c.tl, c.tr, c.br, c.bl)
        start(mut o.b, "div", "c", st)
        o.b.raw_trusted(">")
        o.clip = c
    }
    if svg && !o.svg {
        let st = ""
        px(mut st, "left", 0.0 - o.clip.x)
        px(mut st, "top", 0.0 - o.clip.y)
        let (w, h) = ("", "")
        num(mut w, o.vw)
        num(mut h, o.vh)
        start(mut o.b, "svg", "v", st)
        made(mut o.b, "width", w)
        made(mut o.b, "height", h)
        made(mut o.b, "viewBox", "0 0 $w $h")
        o.b.raw_trusted(" aria-hidden=\"true\">")
        o.svg = true
    }
}

/// Writes a start tag up to its attributes, with its class and its style: `<div class="b" style="…"`.
/// The style is made here of numbers, colours and fixed names (see css.blood), and the tag and
/// class are fixed text, so they are written as they are; whatever comes from the app (words, a
/// label, an address) goes through html's own escaping instead.
priv fn start(mut b: html.Buffer, tag: str, class: str, st: str) {
    b.raw_trusted("<")
    b.raw_trusted(tag)
    b.raw_trusted(" class=\"")
    b.raw_trusted(class)
    b.raw_trusted("\"")
    if !st.is_empty() {
        b.raw_trusted(" style=\"")
        b.raw_trusted(st)
        b.raw_trusted("\"")
    }
}

/// Writes one attribute whose value is made here (numbers, a colour, fixed words).
priv fn made(mut b: html.Buffer, name: str, value: str) {
    b.raw_trusted(" ")
    b.raw_trusted(name)
    b.raw_trusted("=\"")
    b.raw_trusted(value)
    b.raw_trusted("\"")
}

priv fn radii(mut st: str, tl: f32, tr: f32, br: f32, bl: f32) {
    if !(tl > 0.0) && !(tr > 0.0) && !(br > 0.0) && !(bl > 0.0) { return }
    st.push("border-radius:")
    num(mut st, tl)
    st.push("px")
    if tr != tl || br != tl || bl != tl {
        for r in [tr, br, bl] {
            st.push(" ")
            num(mut st, r)
            st.push("px")
        }
    }
    st.push(";")
}

/// A box's place, under the clip that is open.
priv fn place(mut st: str, o: Out, x: f32, y: f32, w: f32, h: f32) {
    px(mut st, "left", x - o.clip.x)
    px(mut st, "top", y - o.clip.y)
    px(mut st, "width", w)
    px(mut st, "height", h)
}

/// Whether a box lies wholly outside the viewport, where the window would not show it either.
priv fn outside(o: Out, x: f32, y: f32, w: f32, h: f32) -> bool {
    x >= o.vw || y >= o.vh || x + w <= 0.0 || y + h <= 0.0
}

priv fn reach(mut o: Out, y: f32) {
    if std.f32.is_finite(y) && y > o.foot { o.foot = y }
}

// What layer and band a thing is painted in, as one number that sorts in paint order.

priv fn key_of(overlay: bool, band: u32) -> u32 { (if overlay { 256u32 } else { 0u32 }) + (band & 255u32) }

priv fn quad_key(q: ui.engine.QuadInst) -> u32 { key_of((q.flags & ui.engine.QUAD_OVERLAY) != 0u32, q.flags >> ui.engine.QUAD_DRAW_BAND_SHIFT) }

priv fn tri_key(t: ui.engine.TriInst) -> u32 {
    let m = std.simd.u32x4.to_array(t.meta)
    key_of((m[1] & ui.engine.QUAD_OVERLAY) != 0u32, m[1] >> ui.engine.TRI_BAND_SHIFT)
}

priv fn image_key(im: ui.engine.ImageInst) -> u32 { key_of((im.flags & ui.engine.QUAD_OVERLAY) != 0u32, im.flags >> ui.engine.IMAGE_DRAW_BAND_SHIFT) }

priv fn stroke_key(k: ui.engine.StrokeInst) -> u32 {
    let m = std.simd.u32x4.to_array(k.meta)
    key_of((m[2] & ui.canvas.STROKE_OVERLAY) != 0u32, m[2] >> ui.engine.STROKE_BAND_SHIFT)
}

priv fn icon_key(ic: ui.engine.IconRun) -> u32 {
    let band = ((ic.kind & ui.engine.ICON_BAND_LO_MASK) >> ui.engine.ICON_BAND_LO_SHIFT) | (ic.weight & ui.engine.ICON_BAND_HI_MASK)
    key_of((ic.kind & ui.engine.ICON_OVERLAY) != 0u8, band.to_u32())
}

priv fn run_key(r: ui.engine.TextRun) -> u32 {
    let band = if (r.align & ui.engine.RUN_BANDED) != 0u8 { std.simd.f32x4.to_array(r.clip)[1].to_bits() } else { 0u32 }
    key_of((r.align & 128u8) != 0u8, band)
}

priv fn add_key(mut keys: Vec<u32>, k: u32) {
    if !keys.contains(k) { keys.push(k) }
}

/// The frame's bytes from `at`, as text.
priv fn words<Msg>(scene: ui.Scene<Msg>, fb: ui.engine.FrameBuffers, at: u32, len: u32) -> str {
    let (from, to) = (at.to_u64(), at.to_u64() + len.to_u64())
    if fb.text.len() > 0 {
        if to > fb.text.len() { return "" }
        return std.text.from_utf8_lossy(fb.text[from..to])
    }
    if to > scene.slab.v.decl.bytes.len() { return "" }
    std.text.from_utf8_lossy(scene.slab.v.decl.bytes[from..to])
}

priv fn quad(mut o: Out, fb: ui.engine.FrameBuffers, q: ui.engine.QuadInst) {
    // A text field's caret and selection are of the moment, not of the page.
    if (q.flags & ui.engine.QUAD_FIELD_MARK) != 0u32 { return }
    let at = std.simd.f32x4.to_array(q.rect)
    if !(at[2] > 0.0) || !(at[3] > 0.0) || outside(o, at[0], at[1], at[2], at[3]) { return }
    let c = if (q.flags & ui.engine.QUAD_CLIP_INDEX) != 0u32 { clip_slot(fb, q.flags >> 16u32) } else { clip_inline(q.clip) }
    if hides(c) { return }
    let fill = std.simd.f16x4.to_array(q.fill)
    let border = std.simd.f16x4.to_array(q.border)
    let shadow = std.simd.f16x4.to_array(q.shadow)
    let r = std.simd.f16x4.to_array(q.radii)
    let st = ""
    let plain = q.kind == ui.engine.QUAD_RECT
    if q.kind == ui.engine.QUAD_VIBRANCY {
        note(mut o, "a vibrancy box is not drawn")
        return
    }
    if q.kind == ui.engine.QUAD_GLASS || q.kind == ui.engine.QUAD_GLASS_PILL { note(mut o, "a glass box is drawn as its flat fill") }
    if q.kind >= ui.engine.QUAD_MATERIAL_BASE { note(mut o, "a custom material is drawn as its flat fill") }
    if (q.flags & ui.engine.QUAD_FROST) != 0u32 { note(mut o, "a frosted backdrop is not blurred") }
    let rim = border[0].to_f32() > 0.0 && std.simd.f16x4.to_array(q.second_ink)[3].to_f32() > 0.0
    let lifted = plain && shadow[3].to_f32() > 0.0
    if !(fill[3].to_f32() > 0.0) && !rim && !lifted && q.kind != ui.engine.QUAD_GRADIENT { return }
    enter(mut o, c, false)
    place(mut st, o, at[0], at[1], at[2], at[3])
    radii(mut st, r[0].to_f32(), r[1].to_f32(), r[2].to_f32(), r[3].to_f32())
    if q.kind == ui.engine.QUAD_GRADIENT {
        st.push(if shadow[0].to_f32() > 0.5 { "background:linear-gradient(to bottom," } else { "background:linear-gradient(to right," })
        ink(mut st, q.fill)
        st.push(",")
        ink(mut st, q.second_ink)
        st.push(");")
        if border[0].to_f32() > 0.0 && shadow[1].to_f32() > 0.0 { note(mut o, "a gradient's inner rim is not drawn") }
    } else if q.kind == ui.engine.QUAD_GLOW {
        note(mut o, "a glow is drawn as a round fade")
        st.push("background:radial-gradient(closest-side,")
        ink(mut st, q.fill)
        st.push(",transparent);")
    } else if fill[3].to_f32() > 0.0 {
        st.push("background:")
        ink(mut st, q.fill)
        st.push(";")
    }
    if plain && (rim || lifted) {
        // The border lies inside the box, as ui's does, so it is an inset shadow and takes no room.
        st.push("box-shadow:")
        if rim {
            st.push("inset 0 0 0 ")
            num(mut st, border[0].to_f32())
            st.push("px ")
            ink(mut st, q.second_ink)
        }
        if lifted {
            if rim { st.push(",") }
            st.push("0 ")
            num(mut st, shadow[1].to_f32())
            st.push("px ")
            num(mut st, shadow[0].to_f32() * 2.0)
            st.push("px ")
            num(mut st, shadow[2].to_f32())
            st.push("px ")
            rgba(mut st, 0u8, 0u8, 0u8, ui.clamp01(shadow[3].to_f32()))
        }
        st.push(";")
    }
    start(mut o.b, "div", "b", st)
    o.b.raw_trusted("></div>")
    reach(mut o, at[1] + at[3])
}

priv fn tri(mut o: Out, fb: ui.engine.FrameBuffers, t: ui.engine.TriInst) {
    let m = std.simd.u32x4.to_array(t.meta)
    let c = clip_slot(fb, m[0])
    if hides(c) { return }
    let (a, b, p) = (std.simd.f32x2.to_array(t.a), std.simd.f32x2.to_array(t.b), std.simd.f32x2.to_array(t.c))
    let (ia, ib, ic) = (std.simd.f16x4.to_array(t.ink_a), std.simd.f16x4.to_array(t.ink_b), std.simd.f16x4.to_array(t.ink_c))
    for i in 0..4u64 {
        if ia[i].to_f32() != ib[i].to_f32() || ia[i].to_f32() != ic[i].to_f32() {
            note(mut o, "a shaded triangle is drawn in its first corner's ink")
            break
        }
    }
    enter(mut o, c, true)
    let pts = ""
    for v in [a, b, p] {
        if !pts.is_empty() { pts.push(" ") }
        num(mut pts, v[0])
        pts.push(",")
        num(mut pts, v[1])
        reach(mut o, v[1])
    }
    let fill = ""
    ink(mut fill, t.ink_a)
    o.b.raw_trusted("<polygon")
    made(mut o.b, "points", pts)
    made(mut o.b, "fill", fill)
    o.b.raw_trusted("/>")
}

priv fn image(mut o: Out, fb: ui.engine.FrameBuffers, im: ui.engine.ImageInst, options: Options) {
    let at = std.simd.f32x4.to_array(im.rect)
    if !(at[2] > 0.0) || !(at[3] > 0.0) || outside(o, at[0], at[1], at[2], at[3]) { return }
    let c = if (im.flags & ui.engine.IMAGE_CLIP_INDEX) != 0u32 { clip_slot(fb, im.flags >> 16u32) } else { clip_inline(im.clip) }
    if hides(c) { return }
    let alpha = std.simd.f16x4.to_array(im.tint)[3].to_f32()
    if !(alpha > 0.0) { return }
    enter(mut o, c, false)
    let st = ""
    place(mut st, o, at[0], at[1], at[2], at[3])
    if alpha < 0.999 {
        st.push("opacity:")
        num(mut st, alpha)
        st.push(";")
    }
    reach(mut o, at[1] + at[3])
    let uv = std.simd.f32x4.to_array(im.uv)
    if uv[0] != 0.0 || uv[1] != 0.0 || uv[2] != 1.0 || uv[3] != 1.0 { note(mut o, "an image shown in part is drawn whole") }
    for known in options.images {
        if known.id == im.image && html.is_safe_url(known.src) {
            start(mut o.b, "img", "b", st)
            let _ = o.b.attr_url("src", known.src)
            let _ = o.b.attr("alt", known.alt)
            o.b.raw_trusted(">")
            return
        }
    }
    note(mut o, "image ${im.image} has no address the page may load: its place is left empty")
    start(mut o.b, "div", "b", st)
    o.b.raw_trusted(" role=\"img\" aria-label=\"image ${im.image}\"></div>")
}

priv fn stroke(mut o: Out, fb: ui.engine.FrameBuffers, k: ui.engine.StrokeInst) {
    let m = std.simd.u32x4.to_array(k.meta)
    let c = clip_slot(fb, m[0])
    if hides(c) { return }
    let (p, e, arc) = (std.simd.f32x4.to_array(k.ctrl), std.simd.f32x4.to_array(k.end_w), std.simd.f16x4.to_array(k.arc))
    let width = e[2] * 2.0
    if !(width > 0.0) { return }
    let d = ""
    if m[3] == ui.engine.STROKE_ARC {
        // The centre, the two angles and the radius; a full turn is two halves, since one SVG arc
        // cannot end where it starts.
        let (cx, cy, a0, a1, r) = (p[0], p[1], p[2], p[3], e[0])
        let span = a1 - a0
        let parts: u64 = if std.f32.abs(span) > std.f32.PI * 1.999 { 2 } else { 1 }
        d.push("M")
        num(mut d, cx + r * std.f32.cos(a0))
        d.push(" ")
        num(mut d, cy + r * std.f32.sin(a0))
        for i in 1..parts + 1 {
            let to = a0 + span * i.to_f32() / parts.to_f32()
            let large = std.f32.abs(span) / parts.to_f32() > std.f32.PI
            d.push("A")
            num(mut d, r)
            d.push(" ")
            num(mut d, r)
            d.push(if large { " 0 1 " } else { " 0 0 " })
            d.push(if span > 0.0 { "1 " } else { "0 " })
            num(mut d, cx + r * std.f32.cos(to))
            d.push(" ")
            num(mut d, cy + r * std.f32.sin(to))
        }
        reach(mut o, cy + r)
    } else {
        d.push("M")
        num(mut d, p[0])
        d.push(" ")
        num(mut d, p[1])
        d.push(if m[3] == ui.engine.STROKE_BEZIER { "Q" } else { "L" })
        if m[3] == ui.engine.STROKE_BEZIER {
            num(mut d, p[2])
            d.push(" ")
            num(mut d, p[3])
            d.push(" ")
        }
        num(mut d, e[0])
        d.push(" ")
        num(mut d, e[1])
        reach(mut o, std.f32.max(p[1], e[1]))
    }
    enter(mut o, c, true)
    let (color, w) = ("", "")
    ink(mut color, k.ink)
    num(mut w, width)
    let (s0, s1) = (arc[0].to_f32(), arc[1].to_f32())
    let cap = (m[2] & ui.CAP_ROUND) != 0u32
    if s0 > 0.0 || s1 < 1.0 {
        // Only a slice of its length shows: the path is one unit long, dashed once.
        let (dash, off) = ("", "")
        num(mut dash, std.f32.max(s1 - s0, 0.0))
        dash.push(" 1")
        num(mut off, 0.0 - s0)
        path(mut o.b, d, color, w, cap)
        made(mut o.b, "pathLength", "1")
        made(mut o.b, "stroke-dasharray", dash)
        made(mut o.b, "stroke-dashoffset", off)
    } else if (m[2] & ui.CAP_DASH) != 0u32 && arc[3].to_f32() > 0.0 {
        let duty = m[1].to_f32() / 255.0
        let dash = ""
        num(mut dash, arc[3].to_f32() * duty)
        dash.push(" ")
        num(mut dash, arc[3].to_f32() * (1.0 - duty))
        path(mut o.b, d, color, w, cap)
        made(mut o.b, "stroke-dasharray", dash)
    } else {
        path(mut o.b, d, color, w, cap)
    }
    o.b.raw_trusted("/>")
}

/// A stroke's path up to its last attribute.
priv fn path(mut b: html.Buffer, d: str, color: str, width: str, round: bool) {
    b.raw_trusted("<path fill=\"none\"")
    made(mut b, "d", d)
    made(mut b, "stroke", color)
    made(mut b, "stroke-width", width)
    made(mut b, "stroke-linecap", if round { "round" } else { "butt" })
}

priv fn icon<Msg>(mut o: Out, scene: ui.Scene<Msg>, fb: ui.engine.FrameBuffers, ic: ui.engine.IconRun, options: Options) {
    let kind = ic.kind & ui.engine.ICON_KIND_MASK
    if kind == ui.engine.ICON_PREWARM { return }
    let at = std.simd.f32x4.to_array(ic.rect)
    if !(at[2] > 0.0) || !(at[3] > 0.0) || ic.rgba[3] == 0u8 || outside(o, at[0], at[1], at[2], at[3]) { return }
    let c = if (ic.kind & ui.engine.ICON_CLIP_INDEX) != 0u8 { clip_slot(fb, std.simd.f32x4.to_array(ic.clip)[0].to_bits()) } else { clip_inline(ic.clip) }
    if hides(c) { return }
    let name = words(scene, fb, ic.byte_off, ic.byte_len)
    enter(mut o, c, false)
    let st = ""
    place(mut st, o, at[0], at[1], at[2], at[3])
    reach(mut o, at[1] + at[3])
    if kind == ui.engine.ICON_EMOJI {
        px(mut st, "font-size", at[3] * 0.85)
        px(mut st, "line-height", at[3])
        st.push("text-align:center;")
        start(mut o.b, "div", "t", st)
        o.b.raw_trusted(">")
        o.b.text(name)
        o.b.raw_trusted("</div>")
        return
    }
    if kind == ui.engine.ICON_SYMBOL {
        for known in options.icons {
            if known.name == name && path_safe(known.path) {
                let (fill, view) = ("", "")
                rgba(mut fill, ic.rgba[0], ic.rgba[1], ic.rgba[2], ic.rgba[3].to_f32() / 255.0)
                num(mut view, known.view)
                start(mut o.b, "svg", "b", st)
                made(mut o.b, "viewBox", "0 0 $view $view")
                o.b.raw_trusted(" role=\"img\"")
                let _ = o.b.attr("aria-label", name)
                o.b.raw_trusted("><path")
                made(mut o.b, "d", known.path)
                made(mut o.b, "fill", fill)
                o.b.raw_trusted("/></svg>")
                return
            }
        }
    }
    note(mut o, "icon $name has no shape: its place is left empty")
    start(mut o.b, "div", "b", st)
    o.b.raw_trusted(" role=\"img\"")
    let _ = o.b.attr("aria-label", name)
    o.b.raw_trusted("></div>")
}

/// The class of a built-in face, or of one the app registered when the options name it.
priv fn face_class(face: u8, options: Options) -> str {
    if face < ui.FACE_USER { return if face <= ui.FACE_TABULAR_MONO { "f$face" } else { "f0" } }
    for f in options.faces { if f.slot == face && font_safe(f.family) { return "u$face" } }
    "f0"
}

priv fn run<Msg>(mut o: Out, scene: ui.Scene<Msg>, fb: ui.engine.FrameBuffers, r: ui.engine.TextRun, options: Options) {
    if r.byte_len == 0u32 || r.rgba[3] == 0u8 { return }
    let at = std.simd.f32x4.to_array(r.rect)
    let shift = std.simd.f32x2.to_array(r.shift)
    if outside(o, at[0] + shift[0], at[1] + shift[1], at[2], at[3]) { return }
    let c = if (r.align & ui.engine.RUN_CLIP_INDEX) != 0u8 { clip_slot(fb, std.simd.f32x4.to_array(r.clip)[0].to_bits()) } else { clip_inline(r.clip) }
    if hides(c) { return }
    let size = r.size_milli.to_f32() / 16.0
    let wrapped = ui.engine.text_run_is_wrapped(r.align, size, at[3])
    if r.face >= ui.FACE_USER && face_class(r.face, options) == "f0" { note(mut o, "face ${r.face} has no font list: its text is set in the page's font") }
    enter(mut o, c, false)
    let st = ""
    place(mut st, o, at[0] + shift[0], at[1] + shift[1], at[2], at[3])
    px(mut st, "font-size", size)
    if !wrapped { px(mut st, "line-height", at[3]) }
    let align = r.align & 3u8
    if align == 1u8 { st.push("text-align:center;") } else if align == 2u8 { st.push("text-align:right;") }
    st.push("color:")
    rgba(mut st, r.rgba[0], r.rgba[1], r.rgba[2], r.rgba[3].to_f32() / 255.0)
    let class = if wrapped { "t w " } else { "t " }
    class.push(face_class(r.face, options))
    start(mut o.b, "div", class, st)
    o.b.raw_trusted(">")
    o.b.text(words(scene, fb, r.byte_off, r.byte_len))
    o.b.raw_trusted("</div>")
    reach(mut o, at[1] + at[3])
}

/// The rules every fragment's elements go by.
priv fn sheet(options: Options) -> str {
    let font = if font_safe(options.font) { options.font.clone() } else { SANS }
    let mono = if font_safe(options.mono) { options.mono.clone() } else { MONO }
    let line = ""
    num(mut line, options.line)
    let out = ".snap{position:relative;overflow:hidden;font-family:$font;-webkit-text-size-adjust:100%;text-size-adjust:100%}.snap .b,.snap .c,.snap .t,.snap .v{position:absolute;box-sizing:border-box;margin:0;padding:0}.snap .c{overflow:hidden}.snap .v{overflow:visible;pointer-events:none}.snap .t{white-space:pre}.snap .w{white-space:pre-wrap;overflow-wrap:break-word;line-height:$line}.snap .f1{font-weight:500}.snap .f2{font-weight:600}.snap .f3{font-weight:700}.snap .f4,.snap .f6{font-family:$mono}.snap .f5{font-weight:300}.snap .f6{font-variant-numeric:tabular-nums}"
    for f in options.faces {
        if font_safe(f.family) { out.push(".snap .u${f.slot}{font-family:${f.family};font-weight:${f.weight}}") }
    }
    out
}

/// Writes the frame, and gives back the page so far with what could not be shown as it is.
priv fn written<Msg>(scene: ui.Scene<Msg>, options: Options) -> Out {
    let fb = ui.engine.FrameBuffers.new()
    fb.ensure_for(scene.slab.v.decl, scene.slab.shown)
    ui.engine.encode_gpu(scene.slab.v.decl, scene.slab.shown, options.theme, mut fb)
    let vp = scene.vp()
    let o = Out { b: html.Buffer.new(), vw: vp.w, vh: vp.h }
    let keys: Vec<u32> = []
    for q in fb.quads { add_key(mut keys, quad_key(q)) }
    for t in fb.tris { add_key(mut keys, tri_key(t)) }
    for im in fb.images { add_key(mut keys, image_key(im)) }
    for k in fb.strokes { add_key(mut keys, stroke_key(k)) }
    for ic in fb.icons { add_key(mut keys, icon_key(ic)) }
    for r in fb.runs { add_key(mut keys, run_key(r)) }
    keys.sort()
    // A clip's wrapper and a shape's SVG stay open while the next thing written goes in the same
    // one (`enter`), so the order written is the order painted and neighbours share a wrapper.
    for key in keys {
        for q in fb.quads { if quad_key(q) == key { quad(mut o, fb, q) } }
        for t in fb.tris { if tri_key(t) == key { tri(mut o, fb, t) } }
        for im in fb.images { if image_key(im) == key { image(mut o, fb, im, options) } }
        for k in fb.strokes { if stroke_key(k) == key { stroke(mut o, fb, k) } }
        for ic in fb.icons { if icon_key(ic) == key { icon(mut o, scene, fb, ic, options) } }
        for r in fb.runs { if run_key(r) == key { run(mut o, scene, fb, r, options) } }
    }
    leave(mut o)
    o
}

/// The frame's box: the size of the scene's viewport, holding every painted thing.
priv fn boxed<Msg>(scene: ui.Scene<Msg>, options: Options) -> html.Html {
    let o = written(scene, options)
    let inner = move o.b
    let st = ""
    px(mut st, "width", o.vw)
    px(mut st, "height", if options.crop { std.f32.min(o.vh, std.f32.ceil(o.foot)) } else { o.vh })
    let b = html.Buffer.new()
    start(mut b, "div", "snap", st)
    b.raw_trusted(">")
    b.html(inner.finish())
    b.raw_trusted("</div>")
    b.finish()
}

/// One frame of a scene as a piece of HTML to put in a page of your own: its rules in a
/// `<style>`, then one box the size of the scene's viewport holding every painted thing where the
/// frame put it. Step the scene first (`still` does); a frame in the middle of a motion is drawn
/// as it stands.
pub fn fragment<Msg>(scene: ui.Scene<Msg>, options: Options) -> html.Html {
    let b = html.Buffer.new()
    b.raw_trusted("<style>")
    b.raw_trusted(sheet(options))
    b.raw_trusted("</style>")
    b.html(boxed(scene, options))
    b.finish()
}

/// What the page of this frame cannot show as the window does, a line a kind: an icon with no
/// shape, an image with no address, a face with no font list, glass, frost, shaded triangles.
/// Empty when the page shows the frame whole.
pub fn audit<Msg>(scene: ui.Scene<Msg>, options: Options) -> Vec<str> {
    let o = written(scene, options)
    o.notes.clone()
}

/// A whole HTML document around a body: the doctype, the language, the character set, a viewport
/// for phones, the title, and the colour scheme (`scheme`: "dark", "light" or "light dark").
priv fn document(body: html.Html, options: Options, scheme: str) -> html.Html {
    let b = html.Buffer.new()
    b.doctype()
    b.raw_trusted("<html")
    let _ = b.attr("lang", options.lang)
    b.raw_trusted(" style=\"color-scheme:")
    b.raw_trusted(scheme)
    b.raw_trusted("\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">")
    b.element("title", [], options.title)
    b.raw_trusted("<style>body{margin:0}@media (prefers-color-scheme:light){.snap-dark{display:none}}@media (prefers-color-scheme:dark){.snap-light{display:none}}")
    b.raw_trusted(sheet(options))
    b.raw_trusted("</style></head><body><main>")
    b.html(body)
    b.raw_trusted("</main></body></html>")
    b.finish()
}

/// One frame of a scene as a whole static HTML document.
pub fn page<Msg>(scene: ui.Scene<Msg>, options: Options) -> html.Html {
    document(boxed(scene, options), options, if options.theme is ui.tokens.Theme.Light { "light" } else { "dark" })
}

/// A whole document holding the same view twice, a scene drawn dark and one drawn light (each
/// encoded with its own theme, whatever `options.theme` says): the reader's system shows the one
/// that fits it, and hides the other from sight and from a screen reader.
pub fn page_pair<Msg>(dark: ui.Scene<Msg>, light: ui.Scene<Msg>, options: Options) -> html.Html {
    let b = html.Buffer.new()
    b.raw_trusted("<div class=\"snap-dark\">")
    b.html(boxed(dark, Options { theme: ui.tokens.Theme.Dark, ..options.clone() }))
    b.raw_trusted("</div><div class=\"snap-light\">")
    b.html(boxed(light, Options { theme: ui.tokens.Theme.Light, ..options.clone() }))
    b.raw_trusted("</div>")
    document(b.finish(), options, "light dark")
}
```

`snap/site.blood`

```blood
namespace snap

/// A route that cannot be written: its address is not a file under the site's folder (see
/// `file_of`), or it is the file of a route before it.
@derive(Eq, Show)
pub struct Unplaced { path: str }

/// Whether a path's segment may name a folder: no slash, backslash or colon in it (a decoded
/// "%2F" would climb, a colon is a drive or a stream on Windows), no leading dot (no hidden file,
/// and never "." or ".."), and no longer than a file name may be.
priv fn folder_name(seg: str) -> bool {
    if seg.is_empty() || seg.len() > 255 || seg.starts_with(".") { return false }
    !seg.contains("/") && !seg.contains("\\") && !seg.contains(":")
}

/// The file an address is written to under `dir`: `<dir>/<path>/index.html`, "/" being
/// `<dir>/index.html`; its search params and hash name no file. None when the address is
/// malformed (`route.Location.parse`: a dot segment, a bad escape, a control character) or a
/// segment may not name a folder, so no address is ever written outside `dir`.
pub fn file_of(dir: str, href: str) -> Option<str> {
    if dir.is_empty() { return .None }
    let at = route.Location.parse(href)?
    let out = dir.clone()
    while out.len() > 1 && out.ends_with("/") { out = out[0..out.len() - 1].clone() }
    for seg in at.segments() {
        if !folder_name(seg) { return .None }
        if !out.ends_with("/") { out.push("/") }
        out.push(seg)
    }
    if !out.ends_with("/") { out.push("/") }
    out.push("index.html")
    .Some(out)
}

/// A static site: each route's page, as `render` makes it, written under `dir` at the file its
/// address names (`file_of`). Every address is checked before anything is written, so a route
/// that cannot be placed fails the whole site and writes nothing. Folders are made as needed; a
/// file already there is replaced, and none is removed. The files written, in the routes' order.
pub fn site<R: route.Route>(routes: [R], dir: str, render: R -> html.Html) -> Vec<str> needs { std.sys.Fs } fails { std.sys.IoError, Unplaced } {
    let files: Vec<str> = []
    for r in routes {
        let path = route.Route.path<R>(r)
        let file = file_of(dir, path) ?? ""
        if file.is_empty() || files.contains(file) { fail Unplaced { path } }
        files.push(file)
    }
    for i in 0..routes.len() {
        let page = render(routes[i])
        let folder = files[i][0..files[i].len() - 11].clone()
        std.sys.Fs.make_dir_all(folder)?
        std.sys.write_text(files[i], page.as_str())?
    }
    files
}
```

### 6.1 snap's tests

`snap/page_tests.blood`

```blood
namespace snap

@derive(Copy, Eq) priv enum Hit { Press }

/// What a test's view draws.
@derive(Copy, Eq) priv enum Shows { Plain, Boxes, Words, Lines, Marks, Rows, Over, Glass, Fade, Long, Wraps }

priv fn white() -> ui.Color { ui.Color.srgb(255u8, 255u8, 255u8, 1.0) }
priv fn red() -> ui.Color { ui.Color.srgb(255u8, 0u8, 0u8, 1.0) }

priv fn sample(s: Shows, mut v: ui.View<Hit>) {
    let root = v.style(ui.Style { bg: .Some(ui.Color.srgb(16u8, 32u8, 48u8, 1.0)), pad: ui.Insets.all(10.0) })
    v.col("root", ui.Box { h: .Fill, gap: 8.0, style: root }) { mut v =>
        match s {
            .Plain => v.text("t", "Hello", ui.StyleId.none()),
            .Boxes => {
                let card = v.style(ui.Style { bg: .Some(ui.Color.srgb(200u8, 100u8, 50u8, 0.5)), border: .Some(white()), border_w: 2.0, radius: 6.0, pad: ui.Insets.all(4.0), opacity: 0.5 })
                v.col("card", ui.Box { style: card }) { mut v => v.text("t", "Tom & <Jerry>", ui.StyleId.none()) }
                let corners = v.style(ui.Style { bg: .Some(red()), radii: .Some(ui.CornerRadii { tl: 1.0, tr: 2.0, br: 3.0, bl: 4.0 }) })
                v.col("corners", ui.Box { h: .Fixed(20.0), style: corners }) { mut _v => }
                let lifted = v.style(ui.Style { bg: .Some(red()), shadow_blur: 4.0, shadow_dy: 2.0, shadow_alpha: 0.5 })
                v.col("lifted", ui.Box { h: .Fixed(20.0), style: lifted }) { mut _v => }
            },
            .Words => {
                let bold = v.style(ui.Style { font: ui.Font { face: ui.FACE_BOLD, explicit_face: true, size_pt: 20.0 }, color: .Some(red()) })
                v.text("b", "Bold", bold)
                let mono = v.style(ui.Style { font: ui.Font { face: ui.FACE_MONO, explicit_face: true } })
                v.text("m", "let x = 1", mono)
                let own = v.style(ui.Style { font: ui.Font { face: ui.FACE_USER, explicit_face: true } })
                v.text("u", "Own face", own)
                let mid = v.style(ui.Style { text_align: .Some(ui.TextAlign.Center) })
                v.text_box("c", "mid", .Fill, .Hug, mid)
                v.button("press", "Press", Hit.Press)
            },
            .Lines => v.canvas("c", ui.Size { w: 100.0, h: 100.0 }) { mut c, _now =>
                let pen = ui.canvas.StrokeStyle { width: 2.0, ink: red() }
                c.line(ui.canvas.Pt.new(0.0, 0.0), ui.canvas.Pt.new(40.0, 20.0), pen)
                c.quad_bezier(ui.canvas.Pt.new(0.0, 0.0), ui.canvas.Pt.new(20.0, 40.0), ui.canvas.Pt.new(40.0, 0.0), pen)
                c.arc(ui.canvas.Pt.new(50.0, 50.0), 10.0, 0.0, std.f32.HALF_PI, pen)
                c.arc(ui.canvas.Pt.new(50.0, 50.0), 20.0, 0.0, std.f32.TAU, pen)
                c.line(ui.canvas.Pt.new(0.0, 60.0), ui.canvas.Pt.new(100.0, 60.0), pen.sliced(0.25, 0.75))
                c.tri_solid(ui.canvas.Pt.new(0.0, 0.0), ui.canvas.Pt.new(10.0, 0.0), ui.canvas.Pt.new(0.0, 10.0), red(), 0u32)
                c.tri(ui.canvas.Pt.new(20.0, 0.0), ui.canvas.Pt.new(30.0, 0.0), ui.canvas.Pt.new(20.0, 10.0), red(), white(), red(), 0u32)
            },
            .Marks => {
                v.icon("i", "star.fill", ui.Size { w: 16.0, h: 16.0 }, ui.IconSpec {})
                v.image("im", ui.Size { w: 30.0, h: 20.0 }, ui.ImageId { raw: 7u32 })
            },
            .Rows => {
                let sc = v.style(ui.Style { bg: .Some(red()), radius: 4.0 })
                v.scroll("s", ui.Box { h: .Fixed(30.0), style: sc }) { mut v =>
                    for i in 0..5u64 { v.text("r$i", "row $i", ui.StyleId.none()) }
                }
            },
            .Over => {
                let ov = v.style(ui.Style { overlay: true, bg: .Some(ui.Color.srgb(0u8, 0u8, 0u8, 1.0)), blocks_input: false })
                v.col("ov", ui.Box { w: .Fixed(80.0), h: .Fixed(30.0), style: ov }) { mut v => v.text("o", "over", ui.StyleId.none()) }
                let under = v.style(ui.Style { bg: .Some(red()) })
                v.col("under", ui.Box { h: .Fixed(20.0), style: under }) { mut v => v.text("u", "under", ui.StyleId.none()) }
            },
            .Glass => {
                let glass = v.style(ui.Style { glass: ui.Glass.Surface, bg: .Some(ui.Color.srgb(255u8, 255u8, 255u8, 0.2)) })
                v.col("g", ui.Box { h: .Fixed(20.0), style: glass }) { mut _v => }
            },
            .Fade => {
                let down = v.style(ui.Style { gradient: .Some(ui.Gradient { from: red(), to: white(), vertical: true }) })
                v.col("down", ui.Box { h: .Fixed(20.0), style: down }) { mut _v => }
                let across = v.style(ui.Style { gradient: .Some(ui.Gradient { from: red(), to: white() }), radius: 3.0 })
                v.col("across", ui.Box { h: .Fixed(20.0), style: across }) { mut _v => }
            },
            .Long => for i in 0..2000u64 { v.text("r$i", "row $i", ui.StyleId.none()) },
            .Wraps => {
                v.text_box("w", "one two three four five six seven eight nine ten eleven twelve", .Fixed(100.0), .Hug, ui.StyleId.none())
            },
        }
    }
}

priv fn bare(_s: Shows, mut v: ui.View<Hit>) {
    v.col("root", ui.Box {}) { mut v => v.text("t", "Hello", ui.StyleId.none()) }
}

priv fn shot(s: Shows) -> ui.Scene<Hit> { still(s, 200.0, 300.0, ui.OutlineText {}, sample) }

priv fn html_of(s: Shows) -> str { fragment(shot(s), Options {}).into_str() }

priv fn count(text: str, what: str) -> u64 { text.split(what).len() - 1 }

/// Where `what` first is in `text`; its length when it is not there.
priv fn at(text: str, what: str) -> u64 { text.find(what) ?? text.len() }

test "numbers are written short" {
    let s = ""
    for x in [10.0f32, 0.5, 0.0 - 3.25, 0.004, 1.999, 12.3456, std.f32.NAN, std.f32.INFINITY] {
        num(mut s, x)
        s.push(" ")
    }
    assert s == "10 0.5 -3.25 0 2 12.35 0 0 "
}

test "colours are hex when opaque and rgba when not" {
    let s = ""
    rgba(mut s, 255u8, 0u8, 16u8, 1.0)
    s.push(" ")
    rgba(mut s, 1u8, 2u8, 3u8, 0.5)
    assert s == "#ff0010 rgba(1,2,3,0.5)"
}

test "a font list and path data take only their own characters" {
    assert font_safe(SANS) && font_safe(MONO) && font_safe("Inter, sans-serif")
    assert !font_safe("") && !font_safe("x;color:red") && !font_safe("a}body{") && !font_safe("\"x\"") && !font_safe("</style>")
    assert path_safe("M12 2l3 7h7l-5.5 4 2 7L12 16z") && path_safe("M0,0 A5 5 0 0 1 10 10")
    assert !path_safe("") && !path_safe("M0 0\"/><script>") && !path_safe("url(x)")
}

test "a page is a whole document" {
    let page = page(shot(.Plain), Options { title: "Tom & <Jerry>", lang: "uk" }).into_str()
    assert page.starts_with("<!DOCTYPE html><html lang=\"uk\" style=\"color-scheme:dark\"><head><meta charset=\"utf-8\">")
    assert page.contains("<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">")
    assert page.contains("<title>Tom &amp; &lt;Jerry&gt;</title>")
    assert page.contains("<main><div class=\"snap\" style=\"width:200px;height:300px;\">")
    assert page.ends_with("</div></main></body></html>")
    assert count(page, "<style>") == 1 && !page.contains("<script")
}

test "a hostile title and language stay text" {
    let page = page(shot(.Plain), Options { title: "</title><script>alert(1)</script>", lang: "\"><script>" }).into_str()
    assert !page.contains("<script")
    assert page.contains("&lt;script&gt;alert(1)")
}

test "a fragment is its rules and one box" {
    let h = html_of(.Plain)
    assert h.starts_with("<style>.snap{position:relative;")
    assert h.ends_with("</div>") && !h.contains("<html") && !h.contains("<!DOCTYPE")
    assert h.contains("<div class=\"snap\" style=\"width:200px;height:300px;\"><div class=\"b\" style=\"left:0px;top:0px;width:200px;height:300px;background:#102030;\"></div>")
}

test "text is where the frame put it, in its size and ink" {
    let h = html_of(.Plain)
    assert h.contains("<div class=\"t f0\" style=\"left:10px;top:10px;width:35px;height:16px;font-size:13px;line-height:16px;color:#f4f4f5\">Hello</div>")
}

test "a box has its fill, radius, border and opacity" {
    let h = html_of(.Boxes)
    // A fill of half alpha under an opacity of a half is a quarter; its border is inside the box.
    assert h.contains("left:10px;top:10px;width:180px;height:24px;border-radius:6px;background:rgba(200,100,50,0.25);box-shadow:inset 0 0 0 2px rgba(255,255,255,0.5);")
    assert h.contains("border-radius:1px 2px 3px 4px;background:#ff0000;")
    assert h.contains("background:#ff0000;box-shadow:0 2px 8px 0px rgba(0,0,0,0.5);")
}

test "text is escaped and takes its node's opacity" {
    let h = html_of(.Boxes)
    assert h.contains("color:rgba(244,244,245,0.5)\">Tom &amp; &lt;Jerry&gt;</div>")
    assert !h.contains("<Jerry>")
}

test "faces are classes, sizes and inks are the run's" {
    let h = html_of(.Words)
    assert h.contains("<div class=\"t f3\"") && h.contains("font-size:20px;") && h.contains("color:#ff0000\">Bold</div>")
    assert h.contains("<div class=\"t f4\"") && h.contains(">let x = 1</div>")
    assert h.contains("text-align:center;") && h.contains(">mid</div>")
    assert h.contains(">Press</div>") && !h.contains("<button")
    assert h.contains(".snap .f3{font-weight:700}") && h.contains(".snap .f4,.snap .f6{font-family:ui-monospace,")
}

test "a registered face takes the font list given for it" {
    let scene = shot(.Words)
    assert audit(scene, Options {}) == ["face 16 has no font list: its text is set in the page's font"]
    assert fragment(scene, Options {}).into_str().contains("<div class=\"t f0\"")
    let named = Options { faces: [Face { slot: ui.FACE_USER, family: "Inter, sans-serif", weight: 500 }] }
    let h = fragment(scene, named).into_str()
    assert h.contains(".snap .u16{font-family:Inter, sans-serif;font-weight:500}") && h.contains("<div class=\"t u16\"")
    assert audit(scene, named).is_empty()
    let hostile = Options { faces: [Face { slot: ui.FACE_USER, family: "x}</style><script>" }] }
    assert !fragment(scene, hostile).into_str().contains("<script")
}

test "a font list that is not one is not written" {
    let h = fragment(shot(.Plain), Options { font: "x}</style><script>alert(1)</script>", mono: "y;}" }).into_str()
    assert !h.contains("<script") && !h.contains("y;}")
    assert h.contains("font-family:system-ui,")
}

test "strokes are one SVG of paths" {
    let h = html_of(.Lines)
    // Triangles and strokes in a row share one SVG.
    assert count(h, "<svg") == 1 && count(h, "</svg>") == 1
    assert h.contains("<svg class=\"v\" style=\"left:0px;top:0px;\" width=\"200\" height=\"300\" viewBox=\"0 0 200 300\" aria-hidden=\"true\">")
    assert h.contains("<path fill=\"none\" d=\"M10 10L50 30\" stroke=\"#ff0000\" stroke-width=\"2\" stroke-linecap=\"butt\"/>")
    assert h.contains("d=\"M10 10Q30 50 50 10\"")
    // A quarter turn clockwise from three o'clock ends at six.
    assert h.contains("d=\"M70 60A10 10 0 0 1 60 70\"")
    // A full turn is two half turns.
    assert h.contains("d=\"M80 60A20 20 0 0 1 40 60A20 20 0 0 1 80 60\"")
}

test "a slice of a stroke is a dash of a path one unit long" {
    let h = html_of(.Lines)
    assert h.contains("d=\"M10 70L110 70\" stroke=\"#ff0000\" stroke-width=\"2\" stroke-linecap=\"butt\" pathLength=\"1\" stroke-dasharray=\"0.5 1\" stroke-dashoffset=\"-0.25\"/>")
}

test "triangles are polygons, a shaded one flat and said" {
    let scene = shot(.Lines)
    let h = fragment(scene, Options {}).into_str()
    assert h.contains("<polygon points=\"10,10 20,10 10,20\" fill=\"#ff0000\"/>")
    assert h.contains("<polygon points=\"30,10 40,10 30,20\" fill=\"#ff0000\"/>")
    assert audit(scene, Options {}) == ["a shaded triangle is drawn in its first corner's ink"]
    // Triangles are painted before strokes.
    assert at(h, "<polygon") < at(h, "<path")
}

test "an icon and an image with nothing given are labelled places" {
    let scene = shot(.Marks)
    let h = fragment(scene, Options {}).into_str()
    assert h.contains("<div class=\"b\" style=\"left:10px;top:10px;width:16px;height:16px;\" role=\"img\" aria-label=\"star.fill\"></div>")
    assert h.contains("<div class=\"b\" style=\"left:10px;top:34px;width:30px;height:20px;\" role=\"img\" aria-label=\"image 7\"></div>")
    assert audit(scene, Options {}) == ["image 7 has no address the page may load: its place is left empty", "icon star.fill has no shape: its place is left empty"]
}

test "an icon given a shape is an SVG in its ink, an image given an address an img" {
    let scene = shot(.Marks)
    let given = Options { icons: [Icon { name: "star.fill", path: "M12 2l3 7h7z" }], images: [Image { id: 7u32, src: "img/cat.png", alt: "A \"cat\"" }] }
    let h = fragment(scene, given).into_str()
    assert h.contains("width:16px;height:16px;\" viewBox=\"0 0 24 24\" role=\"img\" aria-label=\"star.fill\"><path d=\"M12 2l3 7h7z\" fill=\"#f4f4f5\"/></svg>")
    assert h.contains("<img class=\"b\" style=\"left:10px;top:34px;width:30px;height:20px;\" src=\"img/cat.png\" alt=\"A &quot;cat&quot;\">")
    assert audit(scene, given).is_empty()
}

test "a shape or an address that is not one is refused" {
    let scene = shot(.Marks)
    let hostile = Options { icons: [Icon { name: "star.fill", path: "M0 0\"/><script>" }], images: [Image { id: 7u32, src: "javascript:alert(1)" }] }
    let h = fragment(scene, hostile).into_str()
    assert !h.contains("script") && !h.contains("<img")
    assert audit(scene, hostile).len() == 2
}

test "what a scroll clips is inside its clip, placed from its corner" {
    let h = html_of(.Rows)
    assert h.contains("<div class=\"c\" style=\"left:10px;top:10px;width:180px;height:30px;border-radius:4px;\"><div class=\"t f0\" style=\"left:0px;top:0px;")
    // One wrapper holds the rows in a row; rows wholly outside are not in the frame at all.
    assert count(h, "class=\"c\"") == 1
    assert h.contains(">row 0</div>") && h.contains(">row 2</div>") && !h.contains(">row 4</div>")
    assert h.contains(">row 2</div></div>")
}

test "an overlay is written after everything under it" {
    let h = html_of(.Over)
    // Declared first, painted last: its box after the base layer's text, its words after its box.
    assert at(h, ">under</div>") < at(h, "background:#000000;")
    assert at(h, "background:#000000;") < at(h, ">over</div>")
    assert at(h, "background:#ff0000;") < at(h, ">under</div>")
}

test "glass is its flat fill, and said" {
    let scene = shot(.Glass)
    assert audit(scene, Options {}) == ["a glass box is drawn as its flat fill"]
}

test "a gradient is a linear gradient, down or across" {
    let scene = shot(.Fade)
    let h = fragment(scene, Options {}).into_str()
    assert h.contains("left:10px;top:10px;width:180px;height:20px;background:linear-gradient(to bottom,#ff0000,#ffffff);")
    assert h.contains("border-radius:3px;background:linear-gradient(to right,#ff0000,#ffffff);")
    assert audit(scene, Options {}).is_empty()
}

test "the theme inks what has no ink of its own" {
    let scene = shot(.Plain)
    let dark = page(scene, Options {}).into_str()
    let light = page(scene, Options { theme: ui.tokens.Theme.Light }).into_str()
    assert dark.contains("color:#f4f4f5\">Hello") && dark.contains("color-scheme:dark")
    assert !light.contains("color:#f4f4f5\">Hello") && light.contains(">Hello</div>") && light.contains("color-scheme:light")
}

test "a pair holds both and lets the system pick" {
    let scene = shot(.Plain)
    let pair = page_pair(scene, scene, Options { title: "Both" }).into_str()
    assert pair.contains("color-scheme:light dark") && count(pair, "<style>") == 1
    assert pair.contains("@media (prefers-color-scheme:light){.snap-dark{display:none}}")
    assert at(pair, "<div class=\"snap-dark\">") < at(pair, "<div class=\"snap-light\">")
    assert count(pair, ">Hello</div>") == 2 && count(pair, "color:#f4f4f5\">Hello") == 1
}

test "cropping ends the page at the lowest thing painted" {
    let scene = still(Shows.Plain, 200.0, 300.0, ui.OutlineText {}, bare)
    assert fragment(scene, Options {}).into_str().contains("<div class=\"snap\" style=\"width:200px;height:300px;\">")
    assert fragment(scene, Options { crop: true }).into_str().contains("<div class=\"snap\" style=\"width:200px;height:16px;\">")
}

test "text that wraps keeps its box and wraps on the page" {
    let h = html_of(.Wraps)
    assert h.contains("<div class=\"t w f0\" style=\"left:10px;top:10px;width:100px;")
    assert !h.contains("line-height:16px;color:#f4f4f5\">one two")
    assert h.contains(".snap .w{white-space:pre-wrap;overflow-wrap:break-word;line-height:1.23}")
}

test "mono_text measures as a page set in MONO does" {
    let scene = still(Shows.Plain, 200.0, 300.0, mono_text(), sample)
    let h = fragment(scene, Options { font: MONO }).into_str()
    // Five characters of 0.6 em at 13 points.
    assert h.contains("width:39px;height:16px;font-size:13px;line-height:16px;color:#f4f4f5\">Hello</div>")
    assert h.contains(".snap{position:relative;overflow:hidden;font-family:ui-monospace,")
}

test "a frame is written the same every time" {
    let scene = shot(.Boxes)
    assert fragment(scene, Options {}).into_str() == fragment(scene, Options {}).into_str()
    assert page(shot(.Boxes), Options {}).into_str() == page(scene, Options {}).into_str()
}

test "a plain frame has nothing to say" {
    assert audit(shot(.Plain), Options {}).is_empty()
    assert audit(shot(.Boxes), Options {}).is_empty()
    assert audit(shot(.Rows), Options {}).is_empty()
}

test "a long page holds only what its viewport shows, a tall one all of it" {
    // 2000 rows in a 300 point viewport: the frame holds what is in view, and so does the page.
    let short = html_of(.Long)
    assert short.len() < 8000 && short.contains(">row 0</div>") && !short.contains(">row 1999</div>")
    // The same view stepped as tall as its content (2000 rows of 16 points, 8 apart, 10 around)
    // holds every row, at about 150 bytes a row.
    let tall = still(Shows.Long, 200.0, 48020.0, ui.OutlineText {}, sample)
    let whole = fragment(tall, Options {}).into_str()
    assert count(whole, "<div class=\"t f0\"") == 2000 && whole.contains(">row 1999</div>")
    assert whole.len() < 2000 * 160
}
```

`snap/site_tests.blood`

```blood
namespace snap

@derive(Eq, Show)
priv enum Doc { Home, About, Post { slug: str }, Raw { path: str } }

impl route.Route for Doc {
    fn path(r: Doc) -> str {
        match r {
            .Home => "/",
            .About => "/about",
            .Post { slug } => route.joined(["posts", slug.clone()]) ?? "/",
            // An address as it is, sound or not: what a careless `path` could give back.
            .Raw { path } => path.clone(),
        }
    }

    fn parse(at: route.Location) -> Option<Doc> {
        let segs = at.segments()
        if segs.is_empty() { return .Some(.Home) }
        if segs.len() == 1 && segs[0] == "about" { return .Some(.About) }
        if segs.len() == 2 && segs[0] == "posts" { return .Some(.Post { slug: segs[1].clone() }) }
        .None
    }
}

priv fn doc_page(r: Doc) -> html.Html {
    let b = html.Buffer.new()
    b.element("p", [], route.Route.path<Doc>(r))
    b.finish()
}

test "an address names one file under the folder" {
    assert file_of("out", "/") == .Some("out/index.html")
    assert file_of("out", "/about") == .Some("out/about/index.html")
    assert file_of("out/", "/a/b/") == .Some("out/a/b/index.html")
    assert file_of("out", "//a///b") == .Some("out/a/b/index.html")
    assert file_of("/", "/a") == .Some("/a/index.html")
    assert file_of("out", "/a?page=2#top") == .Some("out/a/index.html")
    assert file_of("out", "/caf%C3%A9/hello%20world") == .Some("out/café/hello world/index.html")
}

test "no address is a file outside the folder" {
    for href in ["/..", "/../etc", "/a/../../b", "/.", "/%2e%2e/x", "/%2E%2E", "/a%2Fb", "/..%2Fx", "/a%5Cb", "/a\\b", "/C:", "/a:b", "/.git", "/.env", "/a%00b", "/a%0Ab", "/%zz", "/%ff", "about", "../x", "a/b"] {
        assert file_of("out", href) is .None
    }
    assert file_of("", "/a") is .None
    // No address at all is the home page's, as route reads it.
    assert file_of("out", "") == .Some("out/index.html")
    let long = "/"
    for _ in 0..256u64 { long.push("a") }
    assert file_of("out", long) is .None
}

test "every file an address names starts with the folder and has no dot segment" (seed: u64) {
    let rng = std.rand.seeded(seed)
    let bits = ["a", "..", ".", "%2e%2e", "%2F", "/", "//", "b c", "%5C", "\\", "é", "%00", ":", ".x", "x.", "%25", "+", "?q", "#h"]
    let placed = 0u64
    for _ in 0..400u64 {
        let href = "/"
        for _ in 0..rng.below(6) { href.push(bits[rng.below(bits.len())]) }
        if file_of("out", href) is .Some(file) {
            assert file.starts_with("out/") && file.ends_with("/index.html")
            for seg in file.split("/") { assert seg != ".." && seg != "." && !seg.contains("\\") && !seg.contains(":") && !seg.starts_with(".") }
            assert !file.contains("//")
            placed += 1
        }
    }
    // Some addresses are sound and some are not, so both sides are checked.
    assert placed > 0 && placed < 400
}

test "a site is a file a route" {
    provide { std.sys.MemFs } {
        let files = site([Doc.Home, Doc.About, Doc.Post { slug: "hello world" }], "out", doc_page)?
        assert files == ["out/index.html", "out/about/index.html", "out/posts/hello world/index.html"]
        assert std.sys.Fs.read_text("out/index.html")? == "<p>/</p>"
        assert std.sys.Fs.read_text("out/about/index.html")? == "<p>/about</p>"
        assert std.sys.Fs.read_text("out/posts/hello world/index.html")? == "<p>/posts/hello%20world</p>"
    }
}

test "a file already there is replaced" {
    provide { std.sys.MemFs } {
        std.sys.Fs.make_dir_all("out/about")?
        std.sys.write_text("out/about/index.html", "old")?
        let _ = site([Doc.About], "out", doc_page)?
        assert std.sys.Fs.read_text("out/about/index.html")? == "<p>/about</p>"
    }
}

test "a route that would leave the folder fails the site and writes nothing" {
    provide { std.sys.MemFs } {
        let said = ""
        try {
            let _ = site([Doc.Home, Doc.Raw { path: "/../escape" }], "out", doc_page)?
        } catch {
            Unplaced { path } => said = path.clone(),
            _ => ?,
        }
        assert said == "/../escape"
        assert !std.sys.Fs.exists("out/index.html")? && !std.sys.Fs.exists("escape/index.html")? && !std.sys.Fs.exists("out")?
    }
}

test "two routes of one file fail the site" {
    provide { std.sys.MemFs } {
        let said = ""
        try {
            let _ = site([Doc.About, Doc.Raw { path: "/about/?x=1" }], "out", doc_page)?
        } catch {
            Unplaced { path } => said = path.clone(),
            _ => ?,
        }
        assert said == "/about/?x=1"
        assert !std.sys.Fs.exists("out/about/index.html")?
    }
}

test "no routes make no files" {
    provide { std.sys.MemFs } {
        let none: Vec<Doc> = []
        assert site(none, "out", doc_page)?.is_empty()
    }
}
```

`snap/readme_tests.blood`

```blood
namespace snap

// The README's sample, compiled and run: a two-page site drawn by one view function.

@derive(Eq, Show, Copy)
priv enum Site { Home, Docs }

impl route.Route for Site {
    fn path(r: Site) -> str {
        match r {
            .Home => "/",
            .Docs => "/docs",
        }
    }

    fn parse(at: route.Location) -> Option<Site> {
        let segs = at.segments()
        if segs.is_empty() { return .Some(.Home) }
        if segs.len() == 1 && segs[0] == "docs" { return .Some(.Docs) }
        .None
    }
}

@derive(Copy, Eq) priv enum Never { Nothing }

priv fn draw(at: Site, mut v: ui.View<Never>) {
    let page = v.style(ui.Style { bg: .Some(ui.Color.srgb(250u8, 250u8, 250u8, 1.0)), pad: ui.Insets.all(24.0) })
    let ink = v.style(ui.Style { color: .Some(ui.Color.srgb(20u8, 20u8, 20u8, 1.0)) })
    v.col("page", ui.Box { h: .Fill, gap: 12.0, style: page }) { mut v =>
        v.text("title", if at == Site.Home { "Welcome" } else { "Docs" }, ink)
    }
}

priv fn render(at: Site) -> html.Html {
    let scene = still(at, 800.0, 600.0, mono_text(), draw)
    page(scene, Options { title: if at == Site.Home { "Welcome" } else { "Docs" }, theme: ui.tokens.Theme.Light, font: MONO, crop: true })
}

test "the README's site" {
    provide { std.sys.MemFs } {
        let files = site([Site.Home, Site.Docs], "dist", render)?
        assert files == ["dist/index.html", "dist/docs/index.html"]
        let docs = std.sys.Fs.read_text("dist/docs/index.html")?
        assert docs.contains("<title>Docs</title>") && docs.contains(">Docs</div>") && docs.contains("color-scheme:light")
        assert audit(still(Site.Home, 800.0, 600.0, mono_text(), draw), Options {}).is_empty()
    }
}
```

## 7. The tests, numbered

77 tests, all in the files of sections 3.1 and 6.1, all passing. Each row is the test's name,
its inputs and what is expected; the exact values are the asserts in the code. Tests 1 to 38 are
`route`'s, 39 to 77 `snap`'s. Tests 27 and 71 are properties run on eight seeds. `Page` and
`Tab` are the sample routes of route_tests.blood.

| # | File | Test | Inputs | Expected |
| --- | --- | --- | --- | --- |
| 1 | `route/history_tests` | push goes on, back and forward move among what is kept | History.new(Home); back and forward on a fresh one; push Chat 1, Chat 2; back; forward twice; back three times | false, false; len 3, now Chat 2; Chat 1 with can_forward; Chat 2 then false; true, true, false, now Home |
| 2 | `route/history_tests` | a push drops what forward led to, and the same route is no move | push Chat 1, Chat 2, back; push Chat 1 (where it stands); push Chat 3 | false, len 3, forward kept; then true, len 3, no forward, trail [Home, Chat 1, Chat 3] |
| 3 | `route/history_tests` | replace changes where it is and nothing else | push Chat 1, Chat 2, back; replace(Chat 9) | now Chat 9, len 3; forward is Chat 2; two backs reach Home |
| 4 | `route/history_tests` | the trail is home to here | a fresh history; push Chat 1, Chat 2, back | trail [Home]; trail [Home, Chat 1] |
| 5 | `route/history_tests` | reset goes home and keeps nothing else | reset on a fresh history; push two, back, reset; push one, back, reset | false; true, at Home, len 1, no back, no forward; true (what forward led to is dropped), len 1 |
| 6 | `route/history_tests` | a bounded history drops its oldest route after home | bounded(Home, 3) with Chat 1 to 5 pushed; bounded(Home, 0) with two pushed; new(Home) with 200 pushed | len 3, trail [Home, Chat 4, Chat 5], two backs reach Home; trail [Home, Chat 2] (a cap under 2 is 2); len HISTORY_CAP, now Chat 200, first still Home |
| 7 | `route/history_tests` | back_to stops at the nearest route kept, and drops what it left | Home, Settings General, Settings Keys, Chat 1; back_to "is Settings"; again; back_to "is Missing"; back_to always false at Home | true, now Settings Keys, len 3; false (already on one); true, Home, len 1 (none kept: home); false |
| 8 | `route/history_tests` | a guard lets through, redirects or refuses | gate(signed_in, to), signed out: go Chat 1; again; go Missing; go Settings Keys; again; admit Settings Keys, Missing, Home; signed in: go Settings Keys; go Missing with a named function that passes | Moved; Same; Refused, nothing moves; Redirected, now Find "sign in"; Same; .Some(Find "sign in"), .None, .Some(Home) with len unchanged; Moved; Moved |
| 9 | `route/history_tests` | a guard sees where it is and where it would go | at Chat 1, go Chat 2 with a guard that records its arguments | Moved; it saw exactly [(Chat 1, Chat 2)] |
| 10 | `route/history_tests` | a redirect is guarded again, and a loop of them is refused | a guard redirecting Chat id to Chat id+1 while id < 3, from Chat 1; a guard that always redirects, from Chat 10 | Redirected, now Chat 3, asked 3 times; Refused, now unchanged, asked REDIRECTS_MAX + 1 times |
| 11 | `route/history_tests` | open goes to the route an address names | open("/chats/7?x=1"); open("/chats/7"); open("/chats/x"), open("/%zz"); open("/nowhere") | true, now Chat 7; false (the same route); false, false, unchanged; true, now Missing (the sample's parse names it) |
| 12 | `route/history_tests` | a held route lands when asked, and any other navigation lets go of it | hold, held, land; two holds; a hold then push, back, reset, and a hold of the current route | land pushes the held route once; the later hold wins; any other navigation lets go, so land is false |
| 13 | `route/history_tests` | a guard reads the app's own state, and a held route waits for its data | admit with a guard reading a Data enum (Pending, Ready, Failed); hold while Pending; land when Ready | now stays Home with the route held, then is Chat 7 after land |
| 14 | `route/history_tests` | panels are a history whose home is nothing open | History<Panel> with home None: push Folders, Where, Machines; back_to by keeps(msg); back; replace; reset | trail is outermost first; MenuStep closes nothing; BotFolder closes down to Folders with no forward; a message none keeps closes all; a toggle replaces |
| 15 | `route/location_tests` | an address is a path, search params and a hash | "/chats/7?tab=files&q=a%20b#end" | path "/chats/7", search tab=files and q="a b", hash "end", segments [chats, 7]; href() writes it back and parses to the same value |
| 16 | `route/location_tests` | the path comes out normal | "", "/", "/a//b/", "/a%2fb/c%20d", "/a b", "?x=1", "#top", "/a?#", "/a#b?c=d", "/a?b=c?d", "/a#x%20y" | "/", "/", "/a/b", "/a%2Fb/c%20d", "/a%20b", root with x=1, root with hash top, "/a", hash "b?c=d", b="c?d", hash "x y" written back as "x%20y" |
| 17 | `route/location_tests` | a malformed address is none | "chats/7", "https://example.com/a", "/a/../b", "/a/%2e%2e/b", "/a/./b", "/%zz", "/a?x=%zz", "/a#%zz", "/a%00", "x?y=1" | each .None |
| 18 | `route/location_tests` | href joins a path and its search params | href("/a", no params); href("/a", k="v w") | "/a"; "/a?k=v%20w" |
| 19 | `route/path_tests` | segments decode, skip empties and refuse what is malformed | segments of "/chats/a%20b/", "", "//a///b", "/a%2Fb", "/a+b", "/%zz", "/%4", "/%FF", "/a/../b", "/a/./b", "/%2e%2e/b", "/a%00b", "/a%0Ab" | [chats, "a b"], [], [a, b], ["a/b"], ["a+b"], then .None for each of the eight malformed |
| 20 | `route/path_tests` | joined encodes each segment and refuses what would not read back | joined of [], [chats, "a b"], ["a/b", "c?d#e"], [a, ""], [".."], ["a\nb"], and Cyrillic with a slash | "/", "/chats/a%20b", "/a%2Fb/c%3Fd%23e", .None, .None, .None; the last reads back through segments |
| 21 | `route/pattern_tests` | a pattern is fixed text, parameters and a rest | Pattern.new of "/chats/:id/turn/:n", "/files/*path", "/", "", "chats//:id/" | Lit, Param, Lit, Param; Lit, Rest; no parts; no parts; equal to "/chats/:id" |
| 22 | `route/pattern_tests` | a malformed pattern is none | Pattern.new of "/chats/:", "/files/*", "/chats/:my-id", "/a/:id/b/:id", "/a/:x/*x", "/files/*path/more", "/a/../b", "/a/./b", a tab in a literal | each .None |
| 23 | `route/pattern_tests` | a path matches by its segments | "/chats/:id/turn/:n" against "/chats/7/turn/3", with a trailing slash, with doubled slashes, one segment short, one long, "/Chats/..", ""; "/" against "", "/", "/a" | id=7 n=3 for the first three; .None for the next four; empty params, empty params, .None |
| 24 | `route/pattern_tests` | parameters are decoded, and a malformed path matches nothing | "/tags/:tag" against "a%20b", "a%2Fb", "a+b", "%D0%BF%D1%80", "%zz", "%E0%A4", "..", "%2E%2E"; a literal with a space against "/my%20files/1" | "a b", "a/b", "a+b", "пр", then .None four times; n=1 |
| 25 | `route/pattern_tests` | a rest takes what is left, none or many | "/files/*path" against "/files/a/b/c.txt", "/files", "/files/", "/files/a%20b/c", "/files/a/../b", "/other/a"; "/*all" against "/" | "a/b/c.txt", "", "", "a b/c", .None, .None; all="" |
| 26 | `route/pattern_tests` | fill is the way back from matches | fill with every param, a missing one, an empty one, ".."; "/" with none; a tag "a b/c?d#e%"; a rest "a b/c.txt", "", "a/../b" | "/chats/7/turn/3", .None, .None, .None, "/", "/tags/a%20b%2Fc%3Fd%23e%25" (which matches back to the tag), "/files/a%20b/c.txt", "/files", .None |
| 27 | `route/pattern_tests` | what a parameter holds reads back whatever it is (seeded) | seeded, 8 seeds, 200 values each of 1 to 6 pieces from "a", " ", "/", "?", "#", "%", "+", "&", "=", "п", "é", an emoji, ".", "~", ":", "*" (not "." or "..") | "/x/:v/y" matches its own fill and gives v back, every time |
| 28 | `route/pattern_tests` | a parameter as a number | u64 of "42", "007", "-1", "99999999999999999999", "x1", "+7", "", a missing name; get of a missing name; len; with() twice on one name | 42, 7, then .None six times; .None; 7; the later value replaces the earlier |
| 29 | `route/pattern_tests` | of several patterns that match, the most exact is picked | pick over ["/*rest", "/chats/:id", "/chats/new", "/chats/:id/*more", "/", "/:any"] of "/chats/new", "/chats/7", "/chats/7/a/b", "/", "/about", "/a/b/c", "/%zz"; two equal patterns; no match; an empty list; beats | index 2, 1, 3, 4, 5, 0, .None; index 0 on a tie; .None; .None; fixed beats param beats rest, an end beats a rest, equals do not beat each other |
| 30 | `route/route_tests` | every route's address names it again | round_trips of Home, Chat 7, Turn 7/3, Find "a b&c" page 2, Find "" page 1, File "src/my file.blood", Settings General, Keys, Machines, Missing; their paths | true for all ten; "/chats/7/turn/3", "/find?q=a%20b%26c&page=2", "/files/src/my%20file.blood", "/settings/keys", "/settings" |
| 31 | `route/route_tests` | an address resolves to its route, or to none | resolve<Page> of "/chats/7", "/chats/7/", "/chats/007", "/chats/seven", "/chats/-1", "/find?q=x&page=3#top", "/find?page=x", "/settings/nope", "/nowhere", "/chats/%zz", "/files/a/../../etc/passwd", "chats/7", "" | Chat 7 three times; .None, .None; Find x page 3; Find "" page 1 (defaults); .None (a bad nested tab); Missing; .None, .None, .None; Home |
| 32 | `route/route_tests` | a route whose address does not name it fails the round trip | round_trips(File { path: "a/../b" }) | false: its path cannot be filled, so its address names another route |
| 33 | `route/search_tests` | a query is read into keys and values in order | "tab=files&q=a+b&q=c%20d&flag&empty="; "?a=1" against "a=1"; "", "?"; "a=1&&b=2&"; "a=b=c"; "=x"; "k%3D=v%26" | len 5; tab=files; q first "a b", all ["a b", "c d"]; flag "" and empty ""; missing .None and all() empty; equal; empty; equal to "a=1&b=2"; a="b=c"; ""="x"; "k="="v&" |
| 34 | `route/search_tests` | a malformed query is none | "a=%zz", "a=%4", "%FF=1" | each .None |
| 35 | `route/search_tests` | search params are written so that they read back | encode of q="a b&c=d", tab=files, a Cyrillic key with "é+1" | "q=a%20b%26c%3Dd&tab=files&%D0%BF=%C3%A9%2B1", which parses back equal; an empty Search encodes to "" |
| 36 | `route/search_tests` | with sets a key's only value, without drops it | "a=1&b=2&a=3" with("a", "9"); the same without("a"); "a=1" without("zz") | "b=2&a=9" (one value, at the end); "b=2"; "a=1" |
| 37 | `route/search_tests` | a search param as a number | "n=12&bad=1x&neg=-3&sp=+4": u64 of n, bad, neg, sp, missing | 12, then .None four times ("+4" in a query is " 4") |
| 38 | `route/readme_tests` | the README's walk | the README sample: open "/search?q=blood%20lang"; open two bad addresses; go to a thread signed out, then signed in; back, forward; round_trips; reset | Search { q: "blood lang" }; false twice; Redirected to Login; Moved to "/threads/7"; back and forward walk; true; home with no back |
| 39 | `snap/page_tests` | numbers are written short | num of 10, 0.5, -3.25, 0.004, 1.999, 12.3456, NaN, infinity | "10 0.5 -3.25 0 2 12.35 0 0 " |
| 40 | `snap/page_tests` | colours are hex when opaque and rgba when not | rgba(255,0,16,1.0); rgba(1,2,3,0.5) | "#ff0010"; "rgba(1,2,3,0.5)" |
| 41 | `snap/page_tests` | a font list and path data take only their own characters | font_safe and path_safe on sound lists and path data, and on "", "x;color:red", "a}body{", quotes, "</style>", "M0 0\"/><script>", "url(x)" | true for the sound ones, false for every other |
| 42 | `snap/page_tests` | a page is a whole document | page of a plain view with title "Tom & <Jerry>" and lang "uk" | starts with the doctype, html lang="uk" with color-scheme:dark, charset, viewport; the title escaped; one main, one .snap box of 200 by 300; one style element; no script |
| 43 | `snap/page_tests` | a hostile title and language stay text | page with title "</title><script>alert(1)</script>" and lang "\"><script>" | no "<script" anywhere; the title is escaped text |
| 44 | `snap/page_tests` | a fragment is its rules and one box | fragment of a plain view | starts with its style element, holds one .snap box whose first child is the root box "left:0px;top:0px;width:200px;height:300px;background:#102030;", no html element or doctype |
| 45 | `snap/page_tests` | text is where the frame put it, in its size and ink | text "Hello" in a column padded 10, OutlineText | one div class "t f0" at left 10, top 10, width 35, height 16, font-size 13px, line-height 16px, colour #f4f4f5 |
| 46 | `snap/page_tests` | a box has its fill, radius, border and opacity | a card with fill rgba(200,100,50,0.5), white border 2, radius 6, opacity 0.5; a box with radii 1 2 3 4; a box with a shadow blur 4, dy 2, alpha 0.5 | "border-radius:6px;background:rgba(200,100,50,0.25);box-shadow:inset 0 0 0 2px rgba(255,255,255,0.5);"; "border-radius:1px 2px 3px 4px;"; "box-shadow:0 2px 8px 0px rgba(0,0,0,0.5);" |
| 47 | `snap/page_tests` | text is escaped and takes its node's opacity | text "Tom & <Jerry>" inside the card of opacity 0.5 | written "Tom &amp; &lt;Jerry&gt;" in colour rgba(244,244,245,0.5); no raw "<Jerry>" |
| 48 | `snap/page_tests` | faces are classes, sizes and inks are the run's | a bold red 20 point text, a mono text, a centred text box, a button | class f3 with font-size 20px and #ff0000; class f4; "text-align:center;"; the button's label as text and no button element; the rules for f3 and f4 in the sheet |
| 49 | `snap/page_tests` | a registered face takes the font list given for it | a text in ui.FACE_USER, with no faces given, with a face named, with a hostile family | audit says "face 16 has no font list…" and the class is f0; with Face { slot 16, "Inter, sans-serif", 500 } the rule ".snap .u16{…}" and class u16, audit empty; a hostile family writes no script |
| 50 | `snap/page_tests` | a font list that is not one is not written | Options.font "x}</style><script>alert(1)</script>", mono "y;}" | neither is written; the page falls back to SANS |
| 51 | `snap/page_tests` | strokes are one SVG of paths | a canvas with a line (0,0)-(40,20), a quadratic, a quarter arc of radius 10, a full circle of radius 20, all width 2, red, at offset 10,10 | one svg of the viewport's size; "M10 10L50 30"; "M10 10Q30 50 50 10"; "M70 60A10 10 0 0 1 60 70"; "M80 60A20 20 0 0 1 40 60A20 20 0 0 1 80 60" |
| 52 | `snap/page_tests` | a slice of a stroke is a dash of a path one unit long | a line sliced(0.25, 0.75) | pathLength="1" stroke-dasharray="0.5 1" stroke-dashoffset="-0.25" |
| 53 | `snap/page_tests` | triangles are polygons, a shaded one flat and said | a solid triangle and one with three inks | two polygons, the shaded one in its first ink; audit is exactly ["a shaded triangle is drawn in its first corner's ink"]; polygons come before paths |
| 54 | `snap/page_tests` | an icon and an image with nothing given are labelled places | an icon "star.fill" 16 by 16 and image id 7, 30 by 20, with empty Options | two empty places with role="img", labelled "star.fill" and "image 7"; audit names both |
| 55 | `snap/page_tests` | an icon given a shape is an SVG in its ink, an image given an address an img | the same with Icon { "star.fill", "M12 2l3 7h7z" } and Image { 7, "img/cat.png", alt with quotes } | an svg viewBox 0 0 24 24 with the path filled #f4f4f5; an img with src and alt escaped; audit empty |
| 56 | `snap/page_tests` | a shape or an address that is not one is refused | an icon path "M0 0\"/><script>" and an image src "javascript:alert(1)" | no "script", no img; both fall back to places; audit has 2 lines |
| 57 | `snap/page_tests` | what a scroll clips is inside its clip, placed from its corner | a scroll 30 points tall with radius 4 holding five 16 point rows | one "c" wrapper at 10,10 180 by 30 with border-radius 4px; rows placed from its corner (top 0, 16, 32); rows 0 to 2 present, row 4 absent |
| 58 | `snap/page_tests` | an overlay is written after everything under it | an overlay box declared before a base box with text | the base box, then the base text, then the overlay's box, then its text |
| 59 | `snap/page_tests` | glass is its flat fill, and said | a box with glass: Surface | audit is exactly ["a glass box is drawn as its flat fill"] |
| 60 | `snap/page_tests` | a gradient is a linear gradient, down or across | two gradient boxes, red to white, vertical and horizontal with radius 3 | "background:linear-gradient(to bottom,#ff0000,#ffffff);" and "border-radius:3px;background:linear-gradient(to right,#ff0000,#ffffff);"; audit empty |
| 61 | `snap/page_tests` | the theme inks what has no ink of its own | one scene written with theme Dark and with Light | dark: text #f4f4f5 and color-scheme:dark; light: another ink and color-scheme:light |
| 62 | `snap/page_tests` | a pair holds both and lets the system pick | page_pair(scene, scene, title "Both") | color-scheme:light dark; one style element with the two media rules; .snap-dark before .snap-light; the text twice, once in the dark ink |
| 63 | `snap/page_tests` | cropping ends the page at the lowest thing painted | a 200 by 300 scene whose only content is one 16 point line, crop false and true | height:300px; height:16px |
| 64 | `snap/page_tests` | text that wraps keeps its box and wraps on the page | a 62 character text in a box 100 wide | class "t w f0", width 100px, no single-line line-height; the sheet's pre-wrap rule with line-height 1.23 |
| 65 | `snap/page_tests` | mono_text measures as a page set in MONO does | "Hello" stepped with mono_text(), page font MONO | width 39px (5 x 0.6 x 13); the sheet's font-family starts with ui-monospace |
| 66 | `snap/page_tests` | a frame is written the same every time | fragment twice of one scene; page of two scenes of one state | byte for byte equal |
| 67 | `snap/page_tests` | a plain frame has nothing to say | audit of the plain view, the boxes, the scroll | empty each time |
| 68 | `snap/page_tests` | a long page holds only what its viewport shows, a tall one all of it | 2000 rows in a 300 point viewport; the same stepped 48020 points tall | under 8000 bytes with row 0 and without row 1999; 2000 text runs with row 1999, under 320000 bytes |
| 69 | `snap/site_tests` | an address names one file under the folder | file_of("out", …) of "/", "/about", "out/" with "/a/b/", "//a///b", dir "/" with "/a", "/a?page=2#top", "/caf%C3%A9/hello%20world" | "out/index.html", "out/about/index.html", "out/a/b/index.html", the same, "/a/index.html", "out/a/index.html", "out/café/hello world/index.html" |
| 70 | `snap/site_tests` | no address is a file outside the folder | file_of("out", …) of "/..", "/../etc", "/a/../../b", "/.", "/%2e%2e/x", "/%2E%2E", "/a%2Fb", "/..%2Fx", "/a%5Cb", a raw backslash, "/C:", "/a:b", "/.git", "/.env", "/a%00b", "/a%0Ab", "/%zz", "/%ff", "about", "../x", "a/b"; dir ""; a 256 byte segment; href "" | .None for each; .None; .None; "" is the home page, "out/index.html" |
| 71 | `snap/site_tests` | every file an address names starts with the folder and has no dot segment (seeded) | seeded, 8 seeds, 400 addresses each built from "a", "..", ".", "%2e%2e", "%2F", "/", "//", "b c", "%5C", a backslash, "é", "%00", ":", ".x", "x.", "%25", "+", "?q", "#h" | every file that is given starts with "out/", ends with "/index.html", and has no segment that is "..", ".", starts with a dot or holds a backslash or colon, and no "//"; some are placed and some refused |
| 72 | `snap/site_tests` | a site is a file a route | site of [Home, About, Post "hello world"] into "out" on MemFs | files ["out/index.html", "out/about/index.html", "out/posts/hello world/index.html"], each holding its page |
| 73 | `snap/site_tests` | a file already there is replaced | site of [About] where out/about/index.html holds "old" | the file holds the new page |
| 74 | `snap/site_tests` | a route that would leave the folder fails the site and writes nothing | site of [Home, Raw "/../escape"] | fails Unplaced { path: "/../escape" }; neither out/index.html, escape/index.html nor out exists |
| 75 | `snap/site_tests` | two routes of one file fail the site | site of [About, Raw "/about/?x=1"] | fails Unplaced { path: "/about/?x=1" }; nothing written |
| 76 | `snap/site_tests` | no routes make no files | site of no routes | no files, no failure |
| 77 | `snap/readme_tests` | the README's site | the README sample: a two-route Site enum, one draw function, render with still, mono_text, page, crop; site into "dist" | ["dist/index.html", "dist/docs/index.html"]; the docs page has its title, its text and color-scheme:light; audit empty |

Edge cases the implementer must not lose when moving the code: the encoded dot segment
("%2e%2e", tests 17, 19, 24, 70); the encoded slash inside a parameter (24) and inside a file
name (70); "+" in a path against "+" in a query (19, 33, 35, 37); a redirect loop (10); the bound
keeping home (6); a hold of the current route (12); a hostile font list, icon path, image
address, title and language (43, 49, 50, 56); a clip's rows placed from its corner (57); the
overlay declared first (58); a site that fails before it writes (74, 75).

## 8. Traps of the compiler and of the packages (Blood 0.0.24)

Each of these was hit while compiling the code above. The code already avoids them; they are
listed so that a "simplification" does not walk back into one.

Language:

1. `view_escapes` on a slice of a borrowed `str` parameter kept in a local or used as the
   receiver of `.split` in a function that returns `Option`: `query[from..].split("&")` is
   refused, `query.split("&")` on the whole parameter is fine. `Search.parse` splits the whole
   query and strips the "?" from the first field; `Location.parse` slices straight into call
   arguments.
2. `view_escapes` on a `for` element's field, or a field destructured from a borrowed
   parameter in a `match` arm, put into an owned list or tuple (`[("src", known.src)]`,
   `route.joined(["posts", slug])`): write `.clone()`.
3. `moved_read_param`: a field of a borrowed parameter in a tuple list moves it
   (`("lang", options.lang)`): clone, or pass the field to a function that borrows.
4. `use_after_move` when a value is moved into a list and interpolated later in the same
   expression (`[("width", w), ("viewBox", "0 0 $w $h")]`), and in asserts
   (`== .Some(s)` then `s` again).
5. A capturing closure cannot be stored in a `let`; it goes straight into the call, each time.
   A function that captures nothing is passed by name (`h.go(to, free)`, `still(..., draw)`).
6. A closure with parenthesised, typed parameters needs its return type:
   `{ (from: R, to: R) -> Guard<R> => ... }`; without types, `{ mut v, _now => ... }`.
   A trailing closure cannot stand unparenthesised in an `if` condition: bind the result first.
7. `.clone()` on a type parameter needs `std.Clone`; `std.mem.take` needs `std.Storable`.
   `History` avoids both (`admitted` returns the route; `land` moves `held` out and puts
   `.None` back), so `R` needs only `std.Eq` where it compares.
8. `.Some(x)` in a `match` arm with no expected type is `dot_call`: write `Option.Some(x)`.
9. A type from another package has no `==` unless that package gave it `std.Eq`:
   `options.theme == ui.tokens.Theme.Light` is refused, `options.theme is ui.tokens.Theme.Light`
   compiles.
10. A list of float literals with no typed slot is `untyped_literal`: suffix the first
    (`[10.0f32, 0.5]`).
11. `@derive(Clone)` is refused on an ordinary type (it is automatic); `@derive(Copy)` on a
    generic enum (`Guard<R>`) is fine even when `R` is not Copy, and lint asks for it.
12. `assert cond, message` is not syntax. A `catch` must cover every failure: the arm that
    passes the rest on is `_ => ?`; `_ => value` is lint `silent_catch`.
13. `std.rand.seeded(seed)` and `rng.below(n)`; there is no `std.rand.Rng.new`. A seeded test is
    `test "name" (seed: u64) { ... }` and runs seeds 0 to 7.
14. Lint findings met and fixed: `shadowed_param` (`Guard.Redirect { to: other }`),
    `unused_closure_param` (prefix `_`), `unmarked_copy`, `conditional_assert` (a property test
    whose asserts all sit in a branch: count the branch and assert the count),
    `swappable_str_params` (four `str` parameters in a row: `path` takes `round: bool`).

Packages:

15. **`html.Buffer` refuses silently.** `open`, `element` and `attr` refuse a `style`
    attribute by name, refuse `open` and `close` of `svg` and anything inside one, and refuse
    `html()` inside `svg`; a refusal writes nothing, latches an error, and `finish()` still
    returns the rest. The first prototype compiled, passed a test and produced a page with no
    styles at all. This is why `start`, `made` and the SVG are written with `raw_trusted`, and
    why every test asserts on the styles themselves. Do not move them back to `open`.
16. `ui` does not cull what a plain column lays out below the viewport; only a scroll view
    clips its rows. `snap` skips what is wholly outside the viewport itself (`outside`).
17. `ui.Scene.new<Msg>` needs `Msg: std.Storable`; a scene must be stepped twice
    (`step_outline_with`) before its frame is the settled one. `still` does both.
18. `ui.View.text_box(key, text, w, h, style)` takes two `ui.Sizing` (`Fixed`, `Fill`, `Hug`),
    not a `ui.Box`; `ui.Style.glass` is a `ui.Glass` (`Flat`, `Surface`, `Pill`), not a bool.
19. `std.url.decode_segment` keeps "+", `decode_component` turns it into a space; using the
    wrong one for a path loses every "+" in a file name.
20. JavaScript-side only (for whoever generates Blood from a script): Blood's `${...}` and
    `$name` interpolation inside a JS template literal is interpolated by JS first.

## 9. What is deliberately left out

route:

- A route tree type, route objects, and code generation: the enum is the tree.
- Loaders, pending and error components, caching, preloading: `flow`'s, or the app's. `route`
  must not depend on `flow`; `admit`, `hold` and `land` are the whole seam.
- Guards on `back`, `forward` and `replace` (2.3).
- Optional parameters, regular expressions and typed parameters in a pattern: `parse` does the
  typing (`m.params.u64("id")?`), two patterns do the optional.
- Case-insensitive matching, trailing-slash policies (a trailing slash is always ignored),
  resolving dot segments, absolute URLs (scheme and host are the embedder's), relative links.
- Hash-based routing, a browser binding (`pushState`, `popstate`): a `ui.web` app that wants
  the address bar reads `Route.path(h.now())` after each move and calls `h.open` on a
  `popstate`; that glue is a few lines in the app and belongs to no package until two apps
  have written it.
- Scroll restoration and per-entry state: a route's own fields carry what must survive.
- Persistence of a history: `trail()` mapped through `Route.path` is the saved form, and
  `open` the restore.

snap:

- Hydration, event handlers, scripts, forms, links: the page is inert. A link is not written
  even where the app drew something that acts as one, because the frame holds no targets.
- Semantic roles (headings, buttons, lists) from `scene.a11y`: `ui.engine.Access` holds roles
  and labels, but mapping them onto absolutely placed text needs a second pass that pairs nodes
  with runs; left for a later version, and said in the README.
- Responsive layout: a page is one viewport's frame. For two widths, make two pages, or two
  fragments shown by a media query of your own (as `page_pair` does for the theme).
- Motion: one frame, as it stands. `still` steps twice, which settles layout, not animations
  with a duration; a view that fades in is caught mid-fade unless the app draws it settled.
- Glass, vibrancy, frost, custom materials, Gouraud triangles, a pulse's feather, a part of an
  image, a gradient's rim: drawn flat or not at all, each named by `audit`.
- Rotation and scale of a subtree (`ui.Style.rotation`, `scale`): not handled and not probed
  (section 13).
- Icon shapes and image bytes: `snap` ships no icon set and copies no files. The caller gives
  `Options.icons` and `Options.images`, and copies the image files beside the pages.
- Web fonts: no `@font-face` is written. A caller who wants one adds its own `<link>` around
  a `fragment`, and names the family in `Options.font`.
- A cap on page size, minification, compression, a sitemap, a 404 page, removing stale files.
- `http` glue: `fragment(...).as_str()` is the body; which router answers with it is the
  caller's.

## 10. The READMEs

Both samples below are compiled and run as tests (38 and 77); the README carries them with the
`priv` and the test wrapper as they are, so that a reader can paste them into a test file.

### 10.1 `pkg/route/README.md`

````markdown
# route

Typed routes, params, search params, guards and history for Blood, with no dependency but
`std`. A route is a value of your own enum; an address is how it is written down. The same
routes serve a window, a terminal client and a server.

If you know TanStack Router: your enum is the route tree, `:id` is `$id`, `*rest` is the
splat, `Search` is the search params, a guard is `beforeLoad`, `Guard.Redirect` is
`redirect()`, and `History` is the router's history. There is no code generation: a link to a
route that does not exist does not compile.

```blood
@derive(Eq, Show)
priv enum Screen {
    Inbox
    Thread { id: u64 }
    Search { q: str }
    Login
}

priv fn screens() -> Vec<Pattern> {
    let out: Vec<Pattern> = []
    for text in ["/", "/threads/:id", "/search", "/login"] {
        if Pattern.new(text) is .Some(p) { out.push(p) }
    }
    out
}

impl Route for Screen {
    fn path(r: Screen) -> str {
        match r {
            Screen.Inbox => "/",
            Screen.Thread { id } => "/threads/$id",
            Screen.Search { q } => href("/search", Search.new().with("q", q)),
            Screen.Login => "/login",
        }
    }

    fn parse(at: Location) -> Option<Screen> {
        let m = pick(screens(), at.path)?
        match m.index {
            0 => .Some(Screen.Inbox),
            1 => .Some(Screen.Thread { id: m.params.u64("id")? }),
            2 => .Some(Screen.Search { q: at.search.get("q") ?? "" }),
            3 => .Some(Screen.Login),
            _ => .None,
        }
    }
}

/// The app's rule for who may go where: a thread needs a sign-in.
priv fn guard(signed_in: bool, to: Screen) -> Guard<Screen> {
    if !signed_in && to is Screen.Thread { .. } { Guard.Redirect { to: Screen.Login } } else { Guard.Pass }
}

test "the README's walk" {
    let h = History.new(Screen.Inbox)
    // A link: an address in, a typed route out.
    assert h.open("/search?q=blood%20lang") && h.now() == Screen.Search { q: "blood lang" }
    assert !h.open("/threads/not-a-number") && !h.open("/a/../b")
    // A guarded move, signed out: redirected.
    let went = h.go(Screen.Thread { id: 7 }) { (_from: Screen, to: Screen) -> Guard<Screen> => guard(false, to) }
    assert went == Went.Redirected && h.now() == Screen.Login
    // Signed in: moved. Back and forward walk what is kept.
    let again = h.go(Screen.Thread { id: 7 }) { (_from: Screen, to: Screen) -> Guard<Screen> => guard(true, to) }
    assert again == Went.Moved && Route.path<Screen>(h.now()) == "/threads/7"
    assert h.back() && h.now() == Screen.Login && h.forward() && h.now() == Screen.Thread { id: 7 }
    // Every route's address names it again.
    assert round_trips(Screen.Search { q: "a&b = c/d" }) && round_trips(Screen.Thread { id: 0 })
    assert h.reset() && h.now() == Screen.Inbox && !h.can_back()
}
```

## What it gives

- `Pattern.new("/chats/:id/files/*path")`: fixed text, `:name` parameters, one `*name` rest at
  the end. `matches` gives `Params`; `fill` writes the path back. `pick(patterns, path)`
  chooses among several: fixed text beats a parameter, a parameter beats a rest, whatever the
  order of the list.
- `Search`: the query as ordered pairs; `get`, `all`, `u64`, `with`, `without`, `encode`.
- `Location.parse(href)`: path, search params and hash; `href()` writes it back.
- `trait Route { fn path(r) -> str; fn parse(at: Location) -> Option<Self> }`, `resolve<R>(href)`
  and `round_trips(r)`, the property every route should hold: its address names it again.
- `History<R>`: `push`, `replace`, `back`, `forward`, `back_to`, `reset`, `trail`, `open(href)`;
  `go(to, guard)` with `Guard { Pass, Redirect { to }, Refuse }`.
- `admit`, `hold`, `land`: go to a route once its data is in, the later of two clicks winning.

## Rules worth knowing

- Percent-encoding is done for you, both ways, by `std.url`. A parameter holds the decoded
  text; "%2F" is a slash inside one segment and never splits it. In a path "+" is a plus; in
  a query it is a space.
- A malformed address matches nothing: a bad escape, bytes that are not UTF-8, a control
  character, or a "." or ".." segment, written plainly or encoded. Nothing is resolved.
- Empty segments and a trailing slash are ignored. Matching is case-sensitive.
- A history keeps at most `HISTORY_CAP` (128) routes; past that it drops the oldest after
  home. Home, the route it was made with, is never dropped, and `reset` goes there.
- `back`, `forward` and `replace` are not guarded. A redirect is guarded again, at most
  `REDIRECTS_MAX` (8) times.
- Nested routes are a variant holding a child enum, its pattern ending in a rest that the
  child parses.

## Not here

Loaders and caching (bring your own; the guard is your closure and reads your state), a browser
binding, optional or typed pattern parameters, absolute URLs, scroll restoration.
````

### 10.2 `pkg/snap/README.md`

````markdown
# snap

One frame of a Blood `ui` view as static HTML: for a docs site, a gallery, a crawler, an
email, or a server's answer. The same draw function that draws your window draws the page.

**What it is not.** There is no hydration. The page is inert: no events, no scripts, no
buttons that press. A `ui` view is laid out and painted by `ui`'s own engine, so there is
nothing for a browser to resume. For the app itself in a browser, use `ui.web`. `snap` is
the static half: SSG is `snap.site` at build time, SSR is `snap.fragment` in a request
handler, and both are the same function of state, size and theme.

```blood
@derive(Eq, Show, Copy)
priv enum Site { Home, Docs }

impl route.Route for Site {
    fn path(r: Site) -> str {
        match r {
            .Home => "/",
            .Docs => "/docs",
        }
    }

    fn parse(at: route.Location) -> Option<Site> {
        let segs = at.segments()
        if segs.is_empty() { return .Some(.Home) }
        if segs.len() == 1 && segs[0] == "docs" { return .Some(.Docs) }
        .None
    }
}

@derive(Copy, Eq) priv enum Never { Nothing }

priv fn draw(at: Site, mut v: ui.View<Never>) {
    let page = v.style(ui.Style { bg: .Some(ui.Color.srgb(250u8, 250u8, 250u8, 1.0)), pad: ui.Insets.all(24.0) })
    let ink = v.style(ui.Style { color: .Some(ui.Color.srgb(20u8, 20u8, 20u8, 1.0)) })
    v.col("page", ui.Box { h: .Fill, gap: 12.0, style: page }) { mut v =>
        v.text("title", if at == Site.Home { "Welcome" } else { "Docs" }, ink)
    }
}

priv fn render(at: Site) -> html.Html {
    let scene = still(at, 800.0, 600.0, mono_text(), draw)
    page(scene, Options { title: if at == Site.Home { "Welcome" } else { "Docs" }, theme: ui.tokens.Theme.Light, font: MONO, crop: true })
}

test "the README's site" {
    provide { std.sys.MemFs } {
        let files = site([Site.Home, Site.Docs], "dist", render)?
        assert files == ["dist/index.html", "dist/docs/index.html"]
        let docs = std.sys.Fs.read_text("dist/docs/index.html")?
        assert docs.contains("<title>Docs</title>") && docs.contains(">Docs</div>") && docs.contains("color-scheme:light")
        assert audit(still(Site.Home, 800.0, 600.0, mono_text(), draw), Options {}).is_empty()
    }
}
```

## What it gives

- `still(state, w, h, text, draw)`: a headless scene with `draw` run to a settled frame.
- `page(scene, options)`: a whole document. `fragment(scene, options)`: a piece for a page
  of your own. `page_pair(dark, light, options)`: both themes, the reader's system picking.
- `site(routes, dir, render)`: a file a route, `<dir>/<path>/index.html`. Every address is
  checked first; none can name a file outside `dir` (`file_of`), and a route that cannot be
  placed fails the site before anything is written.
- `audit(scene, options)`: what the page cannot show as the window does, a line a kind.
  Empty means the page is the frame. Assert it in a test.

## What is drawn

Boxes with their fills, radii, borders, shadows and gradients; text, escaped, in its size,
weight, ink and place; lines, curves, arcs and triangles as inline SVG; clips; opacity;
overlays over everything else, in the order the GPU paints.

## Limits, each with a test that shows what is drawn

- **Text is set by the browser.** Boxes were measured by the text system you stepped the
  scene with; the browser uses its own font. For an exact fit, step with `snap.mono_text()`
  and set `font: snap.MONO`, or step with your web font's metrics. (Tests "mono_text measures
  as a page set in MONO does", "text that wraps keeps its box and wraps on the page".)
- **Icons and images need you.** A frame holds an icon's name and an image's number. Give
  `Options.icons` (SVG path data) and `Options.images` (an address and alt text); without
  them their places are left empty, labelled, and named by `audit`. ("an icon and an image
  with nothing given are labelled places".)
- **The page is the viewport.** What lies outside it is not written. For a long page, step
  the scene as tall as its content, or taller with `crop: true`. ("a long page holds only
  what its viewport shows, a tall one all of it", "cropping ends the page at the lowest thing
  painted".)
- **Not drawn as the window draws them:** glass, vibrancy, frost and custom materials (a flat
  fill or nothing), a shaded triangle (flat), a part of an image (whole), motion (one frame),
  rotation and scale. ("glass is its flat fill, and said", "triangles are polygons, a shaded
  one flat and said".)
- **Accessibility is a document's, not an app's.** The page has a language, a title, real
  text in reading order and labelled images. It has no headings, buttons or landmarks: every
  text is a plain block ("faces are classes, sizes and inks are the run's": a button is its
  label). A page people must navigate needs real HTML.
- **One width.** A page is one viewport's frame; make another for another width.

## Safety

Everything your view drew is escaped. `Options` that land in CSS or SVG (a font list, an
icon's path) are checked against a whitelist and dropped when they are anything else; an image
address must be a safe URL. The page holds no script.
````

## 11. Tasks, in order

Work in the `toolkit` worktree. W0 has scaffolded `pkg/route` and `pkg/snap`; keep its
`package.blood` conventions (name, version, how a sibling is named) and replace the placeholder
source files.

1. **route, sources.** Create `pkg/route/path.blood`, `pattern.blood`, `params.blood`,
   `search.blood`, `location.blood`, `route.blood`, `history.blood` exactly as in section 3
   (replacing W0's `route.blood`). No dependency in its manifest.
2. **route, tests.** Create the seven `*_tests.blood` files of section 3.1. In `pkg/route`,
   `blood test` must report 38 passed and `blood lint` 0 findings.
3. **route, README.** `pkg/route/README.md` from 10.1.
4. **snap, manifest.** `pkg/snap/package.blood` with deps `route`, `ui` (`allow_ffi: true`,
   `allow_callbacks: ["blood_ui_live_relayout_cb"]`) and `html`, in the form the tree's other
   packages use for a sibling and for `ui` (compare `pkg/prim/package.blood`). Run
   `blood pkg lock`.
5. **snap, sources.** `pkg/snap/css.blood`, `page.blood`, `site.blood` as in section 6; delete
   the placeholder `snap.blood`.
6. **snap, tests.** The three `*_tests.blood` files of section 6.1. `blood test` must report
   39 passed for `snap` (77 with route's in one workspace) and `blood lint` 0 findings.
7. **snap, README.** `pkg/snap/README.md` from 10.2.
8. **Workspace and guards.** Both are members of the root `workspace.blood`, and
   `layers_tests.blood` has their rows: `route` may name `std` only (forbid `ui`, `html`,
   `flow`, `edit`, `prim`, `snap`, `final`); `snap` may name `std`, `ui`, `html`, `route`
   (forbid `flow`, `edit`, `prim`, `final`). If W0 already added rows, check they say this.
9. **The gate.** From the root: `blood check`, `blood test`, `blood lint`, `blood build`,
   `sh pkg/check.sh`. `pkg/check.sh` builds the packages alone in a workspace of its own; if
   `snap` fails there for want of `ui`'s grants, that is the script's workspace manifest
   (direction E's), not `snap`: report it, do not weaken `snap`'s manifest.
10. **If a later `ui` moves a constant** (`ui.engine.QUAD_*`, `RUN_*`, `ICON_*`,
    `STROKE_*`, `*_BAND_SHIFT`), `page.blood` stops compiling rather than drawing wrongly:
    every bit it reads is a named constant of `ui`, except the overlay bit of a text run
    (`128u8`), a run's alignment (`& 3u8`) and the clip slot's shift (`>> 16u32`), which
    ui 0.0.24 documents in `gpu/abi.blood` and names no constant for. Leave a comment at those
    three if you touch them.
11. **Optional, only if cheap** (each closes a line of section 13): a test with a dashed and a
    round-capped stroke; one with an emoji icon; one view that produces a non-zero draw band;
    opening the gallery's page in a browser once and comparing it with the window.

Do not: add a dependency on `flow` to either package; add roles or links to the page; make
`file_of` accept more; replace `raw_trusted` with `open` (trap 15); move F1's code (that is
direction F's; section 4 is its brief).

## 12. What the other directions must know

- **A (reactivity and data).** `route` does not depend on `flow` and must not. Loading meets
  navigation through `History.admit`, `hold`, `land` (2.4): when a `flow.Resource` lands,
  the app calls `land()`. Nothing is asked of `flow`.
- **C (primitives and kit).** Nothing is needed from `prim` or the kit. `prim.Layer` and
  `prim.dismiss` stay as they are; F builds the layers from `panels.trail()`. A kit that
  wants its gallery snapshotted cleanly draws icons by names `Options.icons` can be given
  shapes for, and avoids glass in what it wants on a page.
- **D (test harness).** `snap.still` is a headless settled scene in one call and
  `snap.fragment` is deterministic text, so a golden-file test of a view is one `assert`.
  `snap.audit` returns lines to assert on. Nothing is required of D.
- **E (open-source packaging).** The gallery's static page is `snap.page(snap.still(...),
  Options { icons, images, ... })`, with `snap.audit(scene, options)` asserted empty (or equal
  to a known list) as its gate. `pkg/check.sh`'s standalone workspace must carry `ui`'s
  grants for `snap`. Renaming the packages `bloodkit.*` changes only `snap`'s `Dep` on
  `route`; both namespaces stay. The README texts are in section 10.
- **F (app migration).** Section 4 is the brief: `route.History<Panel>` with a `Panel.None`
  home, `trail()` for `App.layers`, `back()` for Escape, `back_to { p => p.keeps(msg) }` for
  the ladder, `replace` for toggles, `reset()`. `Route.parse` takes a `route.Location`.
  `Panel` need not implement `Route`: `History<R>` asks only `std.Eq` where it compares.

## 13. What remains uncertain

1. **Draw bands.** The page orders by layer then band, reading each kind's band through
   `ui`'s named shifts and masks. No test view produced a non-zero band, so that branch ran
   only with bands of zero. Overlay order is tested (58).
2. **No browser has been shown the page.** The HTML was checked as text (77 tests) and read by
   eye; nothing rendered it in this work. The mappings most likely to want a nudge once seen:
   the drop shadow's blur (twice sigma), the glow, the vertical centring of single-line text
   by `line-height`, and `Options.line` for wrapped text when a view sets its own
   `Font.line_height`.
3. **Paths compiled but not exercised by a test:** dashed strokes, round caps, a glow box,
   vibrancy, frost, a custom material, an emoji icon, a file icon (drawn as a labelled place),
   an image's tint alpha and uv, an inline (non-slot) clip, a clip slot that is not there.
4. **Rotation and scale** of a subtree: whether `encode_gpu` bakes them into the instances'
   rects was not probed. `snap` writes the rects as they are.
5. **Where a frame's text bytes live.** `words` reads `fb.text` when the encoder filled it
   and `decl.bytes` otherwise; the tests pass on ui 0.0.24. If text comes out empty after an
   upgrade of `ui`, look here first.
6. **SSR inside `http`.** `fragment` returns `html.Html`; answering a request with it was
   not compiled, since it needs only `as_str()` and a test would be the only reason for a
   dependency on `http`.
7. **The sibling dependency's form** (`Dep { name: "route", source: .Path { path: "../route" } }`)
   is what compiled in the scratch workspace; the tree's convention may differ.
8. **`push` of an equal route is no move.** Right for pages and for panels as they behave
   today; an app that wants the same route again as a new entry has no call for it.
