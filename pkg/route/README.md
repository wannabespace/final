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
  text; "%2F" is a slash inside one segment and never splits it. (A `*rest` joins its segments
  with slashes, so there one that was encoded is no longer told apart.) In a path "+" is a plus; in
  a query it is a space.
- A malformed address matches nothing: a bad escape, bytes that are not UTF-8, a control
  character, or a "." or ".." segment, written plainly or encoded. Nothing is resolved.
- Empty segments and a trailing slash are ignored. Matching is case-sensitive.
- A history keeps at most `HISTORY_CAP` (128) routes; past that it drops the oldest after
  home. Home, the route it was made with, is never dropped, and `reset` goes there. `replace` at
  home puts a route in its place, where Back then ends; home is still where `reset` goes.
- `back`, `forward` and `replace` are not guarded. A redirect is guarded again, at most
  `REDIRECTS_MAX` (8) times.
- Nested routes are a variant holding a child enum, its pattern ending in a rest that the
  child parses.

## Not here

Loaders and caching (bring your own; the guard is your closure and reads your state), a browser
binding, optional or typed pattern parameters, absolute URLs, scroll restoration.
