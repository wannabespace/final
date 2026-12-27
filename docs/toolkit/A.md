# A. Reactivity and data: rx and flow

The design of direction A of docs/toolkit/PLAN.md, by its lead, for the implementer. Everything
here was compiled, tested and linted on Blood 0.0.24 in a scratch workspace on 2026-12-27
(`pkg/rx`, `pkg/flow` and two consumer packages standing alone, as `pkg/check.sh` sees them):
`blood check` ok, `blood test` 29 passed (17 rx, 7 flow, 5 in the consumers), `blood lint` 0
findings, the tests also under `--engine vm` and `--release`. The scratch folder does not last;
the code is in this file, whole. Build exactly this. Where the text and the code differ, the code
is right.

## 1. What was decided, and what differs from PLAN.md

The plan's model stands: pull-based reactivity by revision. A write moves a revision; a memo or an
effect is handed its function at the call and runs it again only when a revision it read has
moved; reads are recorded as the function runs. What changed, and each question the plan left open:

1. **A memo's result is a signal nobody else can write.** `Memo.get` returns `view Signal<T>`,
   not a copy of the value. Inside the next memo's function the only ways to read it are
   `.get(mut r)` (recorded) and `.peek()` (said to be unrecorded). The plan's shape, a copied
   value plus `rx.read(full_id)` written by hand, lets the hand-written line be forgotten, and
   then the second memo never hears of the first. That line is gone from every example.
   `Reactor.read` is now `Reactor.track` (Solid's word) and is rarely needed.
2. **A memo starts from a seed** (`r.memo(seed)`), as Solid's `createMemo(fn, initial)` may. There
   is no function to run at creation, so without a seed the value would be an `Option` and every
   read a case; the plan's prototype ended in `m.value.clone() ?? f(mut r)`. With a seed `peek`
   is total and `get` needs no `Clone` bound.
3. **Memo.peek and staleness.** `Memo.peek(m) -> view T` records and checks nothing: it is for
   `draw`. `Memo.fresh(m, r) -> bool` says whether it has run and nothing it read has moved. A
   memo that reads another memo hears of a change only once that one is derived, so the rule for
   a test is: after `update` and the derive, **every** memo is fresh (then every value is right;
   test 1 shows one memo alone saying fresh while the one above it is not). `Memo.as_signal(m, r)`
   is the recorded read where a memo is only lent (an effect, another function); it requires
   `fresh` and traps otherwise, so an out-of-date value cannot become a dependency.
4. **A memo derived inside another memo's function** was wrong in the plan's prototype: the outer
   one recorded only the inner one's id, the inner one was derived nowhere else, so the outer one
   never ran again (reproduced: `5 != 9`). Now a `get` made while a function is running also
   hands that function everything the inner memo read (test 9).
5. **A Stamp for values that are not signals**: `rx.Stamp`, a `Copy` builder
   (`Stamp.new().revs(r, ids).u64(from).f32(width).str(text).finish()`), with `u64`, `i64`,
   `bool`, `f32`, `f64`, `str`, `hash<T: std.Hash>` and `revs`. It is not Blood's
   `std.hash.Hasher` (a byte stream) nor `std.Hash` (one value to a `u64`): it chains words in
   order, and uses `std.hash.mix64`, `std.rand.SPLITMIX_GAMMA` and `std.Hash` for the work, so no
   hash is hand-written. Floats go in by their bits (the app's `width.to_f64().to_u64()` drops
   the fraction: 320.25 and 320.75 are one stamp there).
6. **Collisions.** Each step is `mix64((h + GAMMA) ^ x)`, a bijection in `x` for a given `h` and in
   `h` for a given `x`. So when exactly one `u64`, `i64`, `bool`, float or revision differs, the
   stamp always differs (proved by construction, checked by property test 17). A `str` or a
   hashed value passes through a 64-bit hash first, and several values changing at once can
   cancel: each with a chance of 2^-64. At 120 frames a second and 100 stamps a frame for ten
   years that is 4e12 comparisons, a chance of 2e-7 that one subtree is drawn stale until its
   next change. It does not matter, and the README says the figure rather than "never". The
   plan's whole-word FNV step had the same property for one change but `mix`ed weakly; nothing
   is lost.
7. **Copy on Signal: no.** A copy would be a second value under one revision: a write to one moves
   the revision and leaves the other holding the old value. `Signal` is affine. Blood cannot
   forbid `.clone()`; the doc comment says not to keep one. The lint advice `unmarked_copy`
   on `rx.Signal` is answered the way the lint itself offers: `{ "affine": ["rx.Signal"] }` in
   `blood-lint.json` at the workspace root (with it, 0 findings). That file is not in A's
   folders: see section 9.
8. **A signal of one Reactor meeting another.** An identity that is unique by itself needs a
   global counter, a clock or randomness. Blood refuses the first (`invalid_const_expression`: a
   const cannot hold an `Atomic`), and the other two are host effects, which the VM test engine
   refuses ("host effects require native execution"), so property tests on a tape could not make
   a Reactor at all. So: ids are an `Id { home, at }`, not a bare `u64`. `Reactor.new()` has
   home 0; a program with several reactors names them (`Reactor.named(2)`), and then every
   operation that takes a signal, memo or id of another reactor traps at that call with
   `requires_violation`, blamed on the caller (verified by hand, also under `--release`; a trap
   cannot be asserted in a test). Two reactors with the same name or none cannot be told apart:
   a slot the other never made traps, one it did make is silently the other's (test 14 pins
   this). The README says one Reactor per program, and to name them when there are more.
   The default `Id`, and so a default-made `Signal` or `Memo`, is owned by no reactor and traps
   the same way (slot numbers are kept 1-based for this).
9. **Memory.** A Reactor holds 16 bytes for each signal and memo alive at once (its revision and
   a mark that makes a signal read a thousand times in one run one dependency, test 7), 8 more
   for each released slot waiting, and the reads of the functions running now. A signal is its
   value and 16 bytes; a memo that, a 24-byte list, 16 bytes a dependency and a counter. Nothing
   else grows.
10. **Signals made and dropped at run time.** A dropped one keeps its 16 bytes unless its slot is
    given back: `r.release(s.id())`. The next signal or memo takes the slot, its revision moved
    on, never reset. Since revisions only go up, reuse, a double release or a write through a
    forgotten clone can cost what read the slot one more run and never a stale value (test 13:
    a thousand made and released, the table stays at four slots).
11. **`batch` is gone** (the prototype's unused field): nothing runs on a write. **`touch` was
    considered and left out**: a signal one must remember to touch is the hand-kept counter again.
12. **Resource.due** differs from the plan's words in one place. The plan: "never while one is
    pending". Built: an ask that is out is due again once it has been silent for `retry`. Three of
    the five places F4 moves (`models_asked`, `hosts_asked`, the versions interval) are pure
    throttles with no answer recorded, so with "never while pending" they would ask once and
    never again; and a lost answer would stop any resource for good. Passing `std.i64.MAX` as
    `retry` gives the plan's rule (test F2). Never asked is `asked == 0`, the app's own convention.
13. **Dropped from the plan's list**: `Signal.rev` (it is `r.rev(s.id())`). **Added**:
    `Signal.get_view` (a recorded read without the copy, named by Blood's lexicon: `get` clones,
    `get_view` lends), `Memo.fresh`, `Memo.as_signal`, `Memo.runs`, `Effect.new`, `Effect.runs`,
    `Reactor.new`, `named`, `owns`, `len`, `is_empty`, `release`, `tracking`, `Stamp`.
    Every field is `priv`, so nothing can be built or edited from outside but through these.

### Does it serve F4 and F5? (checked against the app's code)

**F4: yes, as built.** The moves, for F:

| Today | With `flow.Resource<u64>` |
|---|---|
| `listed_at`, `listed_tried`, `App.facts_due` (fetched.blood 246, main.blood 872, 1245 to 1252) | at launch `Resource { now: .Ready(n), asked: at, came: at }` from the kept file; `!url.is_empty() && facts.due(now, FACTS_EVERY, FACTS_RETRY)`; `ask(now)` when the job starts; rows came: `got(n, now)`; none came: `fail("nothing", now)` |
| `models_asked` (models.blood 593, 704) | `due(now, REASK_EVERY, REASK_EVERY)` then `ask(now)`; no answer needs recording |
| `hosts_asked` (machines.blood 102, 172) | the same with `HOSTS_EVERY` |
| `agents.asked` (versions.blood 292) | `due(now, VERSIONS_EVERY, VERSIONS_EVERY)` |
| `storage.asked`, `storage.due` (main.blood 1400) | `(turn_ended && st.due(now, STORAGE_SOON, STORAGE_SOON)) \|\| st.due(now, STORAGE_EVERY, STORAGE_EVERY)`; "never asked" replaces `due: bool = true` |

Three things F must know. The retry wait counts from the failure, not from the ask (the app's
`listed_tried` is set at the ask; the job's own limit is a minute, so at most a minute later).
`>=` replaces the app's `>` (one nanosecond). And `Resource.ask` sets `came` to 0 while the ask
is out, so the model panel's "fetched today" (models.blood 509 reads `listed_at`) must keep its own
time or read `came` before asking. Not for `due`: `files_at` (it also has a key, the folder) and
`ahead_at`/`ahead_next` (two waits of a queue, not a value's age). Leave those.

**F5: partly, and the document says which part.** Three facts found in the app's code:

- **What rx does not do.** The plan's fragility 4 is "a read that is not mixed in is a stale
  transcript". In `draw` the state is read-only and `col_rev` wants its `rev` before its body
  runs, so the list of what a turn's draw reads stays written by hand, with or without rx
  (`Stamp…revs(r, [ids])`). rx removes the other half: a signal's revision moves by itself on a
  write, so `paths_gen` and `pictures_gen` and their nine `+= 1` lines go, and a stamp entry
  cannot be left unbumped. F5's least useful step is therefore `Stamp` alone in place of `mix`
  (no Reactor at all); signals pay where the value itself moves into one (`dark`, `copied`, the
  known paths, the pictures); a memo only where a bench says so, as the plan has it.
- **Where the signals live.** `App {}` is built with its defaults in about 35 places, and a
  signal needs its reactor to be made. So the reactor and the app's signals go in **one field**
  with one constructor (`live: Live = Live.new()`, compiled in section 4, tests 18 and 19), and
  `App` keeps its defaults. Writes are `a.live.copied.set(mut a.live.r, text)`: sibling fields
  lend apart, also inside a method on `App`.
- **A memo over the whole of `App`** (`App.slots()`, `shortcuts(a)`, `App.layers()` all read
  `a` whole) cannot be `derive(a.src, mut a.d, mut a.rx)`: the function reads the place that
  holds the reactor and the memo. It compiles by taking both out for the call with
  `std.mem.take` and putting them back (test 15; `Reactor` and `Memo` derive `Default` for
  exactly this, and a default one traps if it is ever used instead of put back). Five lines per
  memo; the README shows them.

One behaviour change comes with `Stamp.f32`: a width that changes by a fraction now moves the
stamp, where the app's `width.to_f64().to_u64()` did not. That is the right answer, and F's
`view_perf_tests` are where a cost would show.

## 2. The API

`pkg/rx`, namespace `rx`, depends on `std` only (`verify` for its tests).

```text
Id                 @derive(Copy, Eq, Show, Default)   names one signal or memo of one reactor
Reactor            @derive(Default)
  Reactor.new() -> Reactor
  Reactor.named(name: u64) -> Reactor
  Reactor.signal<T>(mut r, move value: T) -> Signal<T>
  Reactor.memo<T>(mut r, move seed: T) -> Memo<T>
  Reactor.track(mut r, id: Id)                      requires r.owns(id)
  Reactor.rev(r, id: Id) -> u64                     requires r.owns(id)
  Reactor.stamp(r, ids: [Id]) -> u64
  Reactor.owns(r, id: Id) -> bool
  Reactor.release(mut r, id: Id)                    requires r.owns(id)
  Reactor.len(r) -> u64        Reactor.is_empty(r) -> bool
  Reactor.tracking(r) -> bool
Signal<T>          @derive(Default)
  Signal.id<T>(s) -> Id
  Signal.get<T: std.Clone>(s, mut r) -> T                      requires r.owns(s.id)
  Signal.get_view<T>(s, mut r) -> view T from { s }            requires r.owns(s.id)
  Signal.peek<T>(s) -> view T from { s }
  Signal.set<T: std.Eq>(mut s, mut r, move value: T) -> bool   requires r.owns(s.id)
  Signal.update<T>(mut s, mut r, f: (mut T) -> ())             requires r.owns(s.id)
Memo<T>            @derive(Default)
  Memo.id<T>(m) -> Id
  Memo.get<T: std.Eq>(mut m, mut r, f: (mut Reactor) -> T from {}) -> view Signal<T> from { m }   requires r.owns(m.out.id)
  Memo.peek<T>(m) -> view T from { m }
  Memo.fresh<T>(m, r) -> bool                                  requires r.owns(m.out.id)
  Memo.as_signal<T>(m, r) -> view Signal<T> from { m }         requires m.fresh(r)
  Memo.runs<T>(m) -> u64
Effect             @derive(Default)
  Effect.new() -> Effect
  Effect.run(mut e, mut r, f: (mut Reactor) -> ()) -> bool     requires e.runs == 0 || e.home == r.home
  Effect.runs(e) -> u64
Stamp              @derive(Copy, Eq, Show)
  Stamp.new() -> Stamp
  Stamp.u64 / i64 / bool / f32 / f64 / str (s, x) -> Stamp
  Stamp.hash<T: std.Hash>(s, x: T) -> Stamp
  Stamp.revs(s, r: Reactor, ids: [Id]) -> Stamp
  Stamp.finish(s) -> u64
```

For a Solid user:

| Solid | rx | What differs |
|---|---|---|
| `createSignal(v)` | `r.signal(v)` | made from a reactor, used with it |
| `count()` | `count.get(mut r)` | the reactor is passed; `get_view` lends instead of copying |
| `setCount(v)` | `count.set(mut r, v)` | equal value: no change, as Solid's default |
| `setList(l => …)`, `{ equals: false }` | `list.update(mut r) { mut l => … }` | in place, always a change |
| `untrack(count)` | `count.peek()` | |
| `createMemo(fn, init)` | `r.memo(init)` and `m.get(mut r) { mut r => … }` | the function is given at each call, and nothing runs until `get` is called |
| `memo()` | the signal `get` returns | read-only; up to date by construction |
| `createEffect(fn)` | `Effect.new()` and `e.run(mut r) { mut r => … }` | runs when you call `run`, if what it read changed |
| `batch`, `on`, `createRoot`, `onCleanup` | none | nothing runs on a write, so there is nothing to batch or to own |

`pkg/flow`, one addition to `resource.blood`:

```blood
/// Whether to ask for it again at `now`: it was never asked for; or it is there and came `every`
/// ago or longer; or it failed `retry` ago or longer; or an ask is out and has brought nothing for
/// `retry`. Never asked is `asked == 0`, so a clock that starts at 0 is not for this.
pub fn Resource.due<T>(r: Resource<T>, now: i64, every: i64, retry: i64) -> bool {
    match r.now {
        .Pending | .Refreshing(_) => r.asked == 0 || now - r.asked >= retry,
        .Ready(_) => now - r.came >= every,
        .Failed(_) => now - r.came >= retry,
    }
}
```

It goes in `pkg/flow/resource.blood` right before `Resource.pending`. Nothing else in `flow`
changes.

## 3. The implementation: pkg/rx/rx.blood, whole, as compiled

```blood
namespace rx

// Reactivity by revision. A stored closure cannot capture in Blood, so nothing subscribes and
// nothing runs on a write: a write moves a revision, and a memo or an effect, handed its function
// at the call, runs it again only when a revision it read has moved. Reads are recorded as the
// function runs.

/// Names one signal or memo of one reactor, for `Reactor.track`, `Reactor.rev`, `Reactor.stamp`,
/// `Stamp.revs` and `Reactor.release`. The default one names nothing, and no reactor owns it.
@derive(Copy, Eq, Show, Default)
pub struct Id { priv home: u64 = 0, priv at: u64 = 0 }

/// The reads of one memo or effect while its function runs.
priv struct Frame { serial: u64, deps: Vec<(u64, u64)> = [] }

/// The revision of every signal and memo made from it, and the reads being recorded. An app has
/// one, beside its signals. It holds 16 bytes for each signal and memo alive at once, whatever
/// their values are; a slot comes back with `release`.
@derive(Default)
pub struct Reactor {
    priv home: u64 = 0,
    priv revs: Vec<u64> = [],
    priv seen: Vec<u64> = [],
    priv spare: Vec<u64> = [],
    priv frames: Vec<Frame> = [],
    priv serial: u64 = 0,
}

/// A reactor with nothing in it.
pub fn Reactor.new() -> Reactor { Reactor {} }

/// A reactor with a name of the caller's choosing, for a program that has several: a signal or
/// memo used with a reactor of another name traps (`requires_violation`) at that call. Reactors
/// with the same name, or none, cannot be told apart.
pub fn Reactor.named(name: u64) -> Reactor { Reactor { home: name } }

/// Whether this reactor made `id` (as far as names tell: see `named`).
pub fn Reactor.owns(r: Reactor, id: Id) -> bool { id.home == r.home && id.at >= 1 && id.at <= r.revs.len() }

/// How many signals and memos it holds a revision for.
pub fn Reactor.len(r: Reactor) -> u64 { r.revs.len() - r.spare.len() }

/// Whether it has none.
pub fn Reactor.is_empty(r: Reactor) -> bool { r.len() == 0 }

/// A slot for a new signal or memo: a released one first, its revision moved on so that
/// whatever read the one before runs again.
priv fn Reactor.slot(mut r: Reactor) -> Id {
    let at = r.spare.pop() ?? 0
    if at > 0 {
        r.revs[at - 1] += 1
        return Id { home: r.home, at }
    }
    r.revs.push(1)
    r.seen.push(0)
    Id { home: r.home, at: r.revs.len() }
}

/// Gives back the slot of a signal or memo that is being dropped for good, for the next one made.
/// Without it a dropped one keeps its 16 bytes. Revisions only go up, so a slot used again, or one
/// released twice or still written, costs what read it one more run and never a stale value.
pub fn Reactor.release(mut r: Reactor, id: Id) requires r.owns(id) {
    r.revs[id.at - 1] += 1
    r.spare.push(id.at)
}

/// Records a read of `id` for the memo or effect whose function is running; nothing outside one.
/// `Signal.get` and `Signal.get_view` call it: call it yourself to depend on a signal or memo
/// that is only at hand as its id.
pub fn Reactor.track(mut r: Reactor, id: Id) requires r.owns(id) { r.note(id.at - 1, r.revs[id.at - 1]) }

/// Records slot `at` at revision `rev` in the frame on top, once a frame.
priv fn Reactor.note(mut r: Reactor, at: u64, rev: u64) {
    let n = r.frames.len()
    if n == 0 { return }
    if r.seen[at] == r.frames[n - 1].serial { return }
    r.seen[at] = r.frames[n - 1].serial
    r.frames[n - 1].deps.push((at, rev))
}

/// The revision of `id`: a number that goes up with each change, and never comes back.
pub fn Reactor.rev(r: Reactor, id: Id) -> u64 requires r.owns(id) { r.revs[id.at - 1] }

/// Whether a memo's or an effect's function is running, so reads are being recorded.
pub fn Reactor.tracking(r: Reactor) -> bool { !r.frames.is_empty() }

priv fn Reactor.bump(mut r: Reactor, id: Id) { r.revs[id.at - 1] += 1 }

priv fn Reactor.open(mut r: Reactor) {
    r.serial += 1
    r.frames.push(Frame { serial: r.serial })
}

priv fn Reactor.close(mut r: Reactor) -> Vec<(u64, u64)> {
    let n = r.frames.len()
    if n == 0 { return [] }
    let deps = std.mem.take(mut r.frames[n - 1].deps)
    r.frames.truncate(n - 1)
    deps
}

/// Whether any of these reads has a newer revision.
priv fn Reactor.moved(r: Reactor, deps: Vec<(u64, u64)>) -> bool {
    for d in deps { if r.revs[d.0] != d.1 { return true } }
    false
}

/// A revision for a memoised view (ui's `col_rev` and `row_rev`): moves when any of these
/// signals or memos changed. With plain values too, build it with `Stamp`.
pub fn Reactor.stamp(r: Reactor, ids: [Id]) -> u64 { Stamp.new().revs(r, ids).finish() }

/// A value with a revision: a write that changes it moves the revision, and with it every memo
/// and effect that read it. Made by `Reactor.signal` and used with that reactor only. It is
/// not `Copy`, and a `.clone()` of one is a second value under the same revision: do not keep one.
@derive(Default)
pub struct Signal<T: Discard> { priv id: Id, priv value: T }

/// A new signal holding `value`.
pub fn Reactor.signal<T>(mut r: Reactor, move value: T) -> Signal<T> { Signal { id: r.slot(), value } }

/// Its name in its reactor.
pub fn Signal.id<T>(s: Signal<T>) -> Id { s.id }

/// A copy of the value, recorded as a read of the memo or effect running.
pub fn Signal.get<T: std.Clone>(s: Signal<T>, mut r: Reactor) -> T requires r.owns(s.id) {
    r.track(s.id)
    s.value.clone()
}

/// The value lent, recorded as a read: `get` without the copy.
pub fn Signal.get_view<T>(s: Signal<T>, mut r: Reactor) -> view T from { s } requires r.owns(s.id) {
    r.track(s.id)
    s.value
}

/// The value lent and nothing recorded: for `draw`, whose state is read-only, and for a read
/// that must not become a dependency (Solid's `untrack`).
pub fn Signal.peek<T>(s: Signal<T>) -> view T from { s } { s.value }

/// Writes `value`. An equal one changes nothing; whether it changed.
pub fn Signal.set<T: std.Eq>(mut s: Signal<T>, mut r: Reactor, move value: T) -> bool requires r.owns(s.id) {
    if s.value == value { return false }
    s.value = move value
    r.bump(s.id)
    true
}

/// Changes the value in place. Always a change: nothing is compared.
pub fn Signal.update<T>(mut s: Signal<T>, mut r: Reactor, f: (mut T) -> ()) requires r.owns(s.id) {
    f(mut s.value)
    r.bump(s.id)
}

/// A derived value: its function runs on the first `get` and again only after a signal or memo
/// it read has changed. The function is handed over at each `get`, so write one function per
/// memo around that call. Everything it reads must be a signal or a memo: a plain value that
/// changes is not heard.
@derive(Default)
pub struct Memo<T: Discard> { priv out: Signal<T>, priv deps: Vec<(u64, u64)> = [], priv runs: u64 = 0 }

/// A new memo. It holds `seed` until its first `get` (there is no function to run yet), which
/// is what `peek` shows before then.
pub fn Reactor.memo<T>(mut r: Reactor, move seed: T) -> Memo<T> { Memo { out: r.signal(move seed) } }

/// Its name in its reactor.
pub fn Memo.id<T>(m: Memo<T>) -> Id { m.out.id }

/// Brings the memo up to date, running `f` if it never ran or something it read has changed,
/// and lends its value as a signal nobody else can write: read it with `get` inside another
/// memo's or an effect's function and it is a dependency of that one. A result equal to the last
/// moves nothing that read it. Called inside another memo's function, what this one read
/// becomes that one's dependency too.
pub fn Memo.get<T: std.Eq>(mut m: Memo<T>, mut r: Reactor, f: (mut Reactor) -> T from {}) -> view Signal<T> from { m } requires r.owns(m.out.id) {
    m.derive(mut r, f)
    if r.tracking() { for d in m.deps { r.note(d.0, d.1) } }
    m.out
}

priv fn Memo.derive<T: std.Eq>(mut m: Memo<T>, mut r: Reactor, f: (mut Reactor) -> T from {}) {
    if m.runs > 0 && !r.moved(m.deps) { return }
    r.open()
    let value = f(mut r)
    m.deps = r.close()
    m.runs += 1
    if m.out.value != value {
        m.out.value = move value
        r.bump(m.out.id)
    }
}

/// The value as last derived, lent, with nothing recorded and nothing checked: for `draw`. It
/// may be out of date; `fresh` tells.
pub fn Memo.peek<T>(m: Memo<T>) -> view T from { m } { m.out.value }

/// Whether it has run and nothing it read has changed since. A memo that reads another memo
/// hears of a change only once that one is derived, so the values are all up to date when every
/// memo is fresh: a test asserts that after `update`, before `draw` peeks.
pub fn Memo.fresh<T>(m: Memo<T>, r: Reactor) -> bool requires r.owns(m.out.id) { m.runs > 0 && !r.moved(m.deps) }

/// Its value as a signal nobody else can write, where the memo is only lent (an effect, another
/// function): a tracked read without deriving. The memo must be fresh.
pub fn Memo.as_signal<T>(m: Memo<T>, r: Reactor) -> view Signal<T> from { m } requires m.fresh(r) { m.out }

/// How many times its function has run.
pub fn Memo.runs<T>(m: Memo<T>) -> u64 { m.runs }

/// A side effect: its function runs on the first `run` and again only after a signal or memo it
/// read has changed.
@derive(Default)
pub struct Effect { priv home: u64 = 0, priv deps: Vec<(u64, u64)> = [], priv runs: u64 = 0 }

/// A new effect, which has not run.
pub fn Effect.new() -> Effect { Effect {} }

/// Runs `f` if it never ran or something it read has changed; whether it ran. An effect that
/// writes a signal it read runs once more on the next call.
pub fn Effect.run(mut e: Effect, mut r: Reactor, f: (mut Reactor) -> ()) -> bool requires e.runs == 0 || e.home == r.home {
    if e.runs > 0 && !r.moved(e.deps) { return false }
    e.home = r.home
    r.open()
    f(mut r)
    e.deps = r.close()
    e.runs += 1
    true
}

/// How many times its function has run.
pub fn Effect.runs(e: Effect) -> u64 { e.runs }

/// A revision built from what a view reads, for ui's `col_rev` and `row_rev`: signals by their
/// revisions, plain values by themselves, in order. One value that differs always gives another
/// stamp for `u64`, `i64`, `bool`, `f32`, `f64` and revisions; `str` and `hash` go through a
/// 64-bit hash first, and several values that differ at once can give the same stamp, each with
/// a chance of 1 in 2^64.
@derive(Copy, Eq, Show)
pub struct Stamp { priv h: u64 }

pub fn Stamp.new() -> Stamp { Stamp { h: std.hash.FNV_BASIS } }

pub fn Stamp.u64(s: Stamp, x: u64) -> Stamp { Stamp { h: std.hash.mix64(s.h.wrapping_add(std.rand.SPLITMIX_GAMMA) ^ x) } }

pub fn Stamp.i64(s: Stamp, x: i64) -> Stamp { s.u64(x.to_u64()) }

pub fn Stamp.bool(s: Stamp, x: bool) -> Stamp { s.u64(if x { 1 } else { 0 }) }

/// By its bits: every fraction counts, and 0.0 is not -0.0.
pub fn Stamp.f32(s: Stamp, x: f32) -> Stamp { s.u64(x.to_bits().to_u64()) }

/// By its bits, as `f32`.
pub fn Stamp.f64(s: Stamp, x: f64) -> Stamp { s.u64(x.to_bits()) }

/// Its length, then its bytes' hash.
pub fn Stamp.str(s: Stamp, x: str) -> Stamp { s.u64(x.len()).u64(x.hash()) }

/// Any value that hashes (`@derive(Hash)`).
pub fn Stamp.hash<T: std.Hash>(s: Stamp, x: T) -> Stamp { s.u64(x.hash()) }

/// The revisions of these signals and memos.
pub fn Stamp.revs(s: Stamp, r: Reactor, ids: [Id]) -> Stamp {
    let out = s
    for id in ids { out = out.u64(r.rev(id)) }
    out
}

/// The revision to hand to the view.
pub fn Stamp.finish(s: Stamp) -> u64 { s.h }
```

`pkg/rx/package.blood` stays as W0 left it (`name: "rx"`, `test_deps: [Dep { name: "verify", source: .Blood }]`).
The inline test W0 put in `rx.blood` goes; the tests are `rx_tests.blood`.

## 4. The tests

### pkg/rx/rx_tests.blood, whole, as compiled (17 tests)

```blood
namespace rx

// The shape every use takes: sources, derived values and the reactor are separate places at
// the call. A closure captures its whole root place, so this is refused:
//
//     s.full.get(mut s.rx) { mut rx => s.first.get(mut rx) }
//
//     [access] rejected call_aliases: call mutably borrows `s` while another argument also uses it
//
// and this is accepted: derive(m.src, mut m.d, mut m.rx).

struct Src { first: Signal<str>, last: Signal<str>, shout: Signal<bool> }
struct Derived { full: Memo<str>, shown: Memo<str> }
struct Model { rx: Reactor, src: Src, d: Derived }

fn Model.new() -> Model {
    let rx = Reactor.new()
    let src = Src { first: rx.signal("Ada"), last: rx.signal("Lovelace"), shout: rx.signal(false) }
    let d = Derived { full: rx.memo(""), shown: rx.memo("") }
    Model { rx, src, d }
}

fn derive(src: Src, mut d: Derived, mut rx: Reactor) {
    let full = d.full.get(mut rx) { mut rx => "${src.first.get(mut rx)} ${src.last.get(mut rx)}" }
    let _ = d.shown.get(mut rx) { mut rx => if src.shout.get(mut rx) { full.get(mut rx).upper() } else { full.get(mut rx) } }
}

// A method writes a signal beside its reactor: sibling fields lend apart.
fn Model.rename(mut m: Model, first: str) -> bool { m.src.first.set(mut m.rx, first.clone()) }

// What a draw function does: its state read-only, values by peek, a revision by stamp.
fn drawn(m: Model) -> (str, u64) { (m.d.shown.peek().to_owned(), m.rx.stamp([m.d.shown.id(), m.src.shout.id()])) }

test "a memo runs once, again after a signal it read changed, and not on an equal write" {
    let m = Model.new()
    assert !m.d.full.fresh(m.rx) && m.d.full.peek() == ""
    derive(m.src, mut m.d, mut m.rx)
    assert m.d.shown.peek() == "Ada Lovelace"
    derive(m.src, mut m.d, mut m.rx)
    assert m.d.full.runs() == 1 && m.d.shown.runs() == 1
    assert !m.rename("Ada")
    derive(m.src, mut m.d, mut m.rx)
    assert m.d.full.runs() == 1
    assert m.rename("Grace")
    assert !m.d.full.fresh(m.rx)
    // Its own reads did not move yet: only once the memo above it is derived does it hear.
    assert m.d.shown.fresh(m.rx)
    derive(m.src, mut m.d, mut m.rx)
    assert m.d.full.runs() == 2 && m.d.shown.runs() == 2 && m.d.shown.peek() == "Grace Lovelace"
    assert m.d.full.fresh(m.rx) && m.d.shown.fresh(m.rx)
}

test "a memo whose result is equal does not move the memos that read it" {
    let rx = Reactor.new()
    let word = rx.signal("abc")
    let len = rx.memo(0u64)
    let wide = rx.memo(false)
    for text in ["abc", "xyz", "wxyz"] {
        let _ = word.set(mut rx, text.clone())
        let n = len.get(mut rx) { mut rx => word.get_view(mut rx).len() }
        let _ = wide.get(mut rx) { mut rx => n.get(mut rx) > 3 }
    }
    assert len.runs() == 3 && wide.runs() == 2 && wide.peek()
}

test "a branch read only sometimes is a dependency only then" {
    let rx = Reactor.new()
    let on = rx.signal(false)
    let a = rx.signal(1u64)
    let b = rx.signal(10u64)
    let seen: Vec<u64> = []
    let e = Effect.new()
    assert e.run(mut rx) { mut rx => seen.push(if on.get(mut rx) { a.get(mut rx) } else { b.get(mut rx) }) }
    // `a` was not read: changing it runs nothing.
    let _ = a.set(mut rx, 2)
    assert !e.run(mut rx) { mut rx => seen.push(if on.get(mut rx) { a.get(mut rx) } else { b.get(mut rx) }) }
    let _ = on.set(mut rx, true)
    assert e.run(mut rx) { mut rx => seen.push(if on.get(mut rx) { a.get(mut rx) } else { b.get(mut rx) }) }
    // Now `b` is not read.
    let _ = b.set(mut rx, 11)
    assert !e.run(mut rx) { mut rx => seen.push(if on.get(mut rx) { a.get(mut rx) } else { b.get(mut rx) }) }
    let _ = a.set(mut rx, 3)
    assert e.run(mut rx) { mut rx => seen.push(if on.get(mut rx) { a.get(mut rx) } else { b.get(mut rx) }) }
    assert seen == [10, 2, 3]
}

test "an effect reads a memo it is only lent as a signal, and runs when the memo's value changed" {
    let m = Model.new()
    let said: Vec<str> = []
    let e = Effect.new()
    for first in ["Ada", "Ada", "Grace", "Grace"] {
        let _ = m.rename(first)
        derive(m.src, mut m.d, mut m.rx)
        let shown = m.d.shown.as_signal(m.rx)
        let _ = e.run(mut m.rx) { mut rx => said.push(shown.get(mut rx)) }
    }
    assert said == ["Ada Lovelace", "Grace Lovelace"] && e.runs() == 2
}

test "an effect that reads nothing runs once" {
    let rx = Reactor.new()
    let n: u64 = 0
    let e = Effect.new()
    assert e.run(mut rx) { mut _rx => n += 1 }
    assert !e.run(mut rx) { mut _rx => n += 1 }
    assert n == 1
}

test "peek records nothing, and nothing is recorded outside a memo or effect" {
    let rx = Reactor.new()
    let a = rx.signal(1u64)
    let b = rx.signal(2u64)
    assert !rx.tracking()
    assert a.get(mut rx) == 1
    let sum = rx.memo(0u64)
    let _ = sum.get(mut rx) { mut rx => a.get(mut rx) + b.peek() }
    assert sum.peek() == 3 && sum.deps.len() == 1
    let _ = b.set(mut rx, 5)
    let _ = sum.get(mut rx) { mut rx => a.get(mut rx) + b.peek() }
    assert sum.runs() == 1 && sum.peek() == 3
    assert !rx.tracking()
}

test "a signal read many times in one run is one dependency" {
    let rx = Reactor.new()
    let a = rx.signal(2u64)
    let b = rx.signal(3u64)
    let total = rx.memo(0u64)
    let _ = total.get(mut rx) { mut rx =>
        let out: u64 = 0
        for i in 0..1000u64 { out += a.get(mut rx) + b.get(mut rx) }
        out
    }
    assert total.peek() == 5000 && total.deps.len() == 2
}

test "update changes in place and always moves the revision; set moves it only for a new value" {
    let rx = Reactor.new()
    let rows: Signal<Vec<str>> = rx.signal([])
    let before = rx.rev(rows.id())
    rows.update(mut rx) { mut v => v.push("a") }
    rows.update(mut rx) { mut v => v.sort() }
    assert rx.rev(rows.id()) == before + 2 && rows.peek().len() == 1
    assert !rows.set(mut rx, ["a"]) && rx.rev(rows.id()) == before + 2
    assert rows.set(mut rx, ["b"]) && rx.rev(rows.id()) == before + 3
    let count = rx.memo(0u64)
    let _ = count.get(mut rx) { mut rx => rows.get_view(mut rx).len() }
    assert count.peek() == 1
}

test "a memo derived inside another memo's function is a dependency of it" {
    let rx = Reactor.new()
    let a = rx.signal(2u64)
    let double = rx.memo(0u64)
    let plus = rx.memo(0u64)
    for want in [5u64, 5, 9] {
        if want == 9 { let _ = a.set(mut rx, 4) }
        let _ = plus.get(mut rx) { mut rx => double.get(mut rx) { mut rx => a.get(mut rx) * 2 }.get(mut rx) + 1 }
        assert plus.peek() == want
    }
    assert double.runs() == 2 && plus.runs() == 2
}

test "an effect that writes what it read runs once more, then rests" {
    let rx = Reactor.new()
    let n = rx.signal(0u64)
    let e = Effect.new()
    let runs: u64 = 0
    for i in 0..4u64 {
        if (e.run(mut rx) { mut rx => if n.get(mut rx) < 2 { let _ = n.set(mut rx, n.peek() + 1) } }) { runs += 1 }
    }
    assert runs == 3 && n.peek() == 2
}

test "a stamp moves exactly with the signals it names" {
    let m = Model.new()
    derive(m.src, mut m.d, mut m.rx)
    let (text, s0) = drawn(m)
    assert text == "Ada Lovelace" && drawn(m).1 == s0
    // An equal write, and a write the stamp does not name that changes nothing it names.
    let _ = m.rename("Ada")
    derive(m.src, mut m.d, mut m.rx)
    assert drawn(m).1 == s0
    let _ = m.rename("Grace")
    // Not derived yet: the memo's revision has not moved, so neither has the stamp.
    assert drawn(m).1 == s0
    derive(m.src, mut m.d, mut m.rx)
    let s1 = drawn(m).1
    assert s1 != s0
    let _ = m.src.shout.set(mut m.rx, true)
    assert drawn(m).1 != s1
    assert m.rx.stamp([]) == Stamp.new().finish()
    assert m.rx.stamp([m.src.first.id(), m.src.last.id()]) != m.rx.stamp([m.src.last.id(), m.src.first.id()])
}

@derive(Hash)
struct Tone { hue: u64, name: str }

test "a stamp of plain values keeps their order, their bounds and their fractions" {
    let s = Stamp.new()
    assert s.u64(1).u64(2) != s.u64(2).u64(1)
    assert s.u64(0) != s && s.u64(0).u64(0) != s.u64(0)
    assert s.str("ab").str("c") != s.str("a").str("bc")
    assert s.str("") != s && s.str("").str("") != s.str("")
    assert s.f32(320.25) != s.f32(320.75) && s.f32(0.0) != s.f32(-0.0)
    assert s.f64(1.5) != s.f64(1.25)
    assert s.bool(true) != s.bool(false)
    assert s.i64(-1) != s.i64(1)
    assert s.hash(Tone { hue: 1, name: "red" }) != s.hash(Tone { hue: 1, name: "rust" })
    assert s.u64(7).str("x").finish() == Stamp.new().u64(7).str("x").finish()
}

test "a released slot is used again, and what read it runs once more, never stale" {
    let rx = Reactor.new()
    let keep = rx.signal(1u64)
    let gone = rx.signal(2u64)
    let sum = rx.memo(0u64)
    let _ = sum.get(mut rx) { mut rx => keep.get(mut rx) + gone.get(mut rx) }
    assert rx.len() == 3 && !rx.is_empty() && Reactor.new().is_empty()
    rx.release(gone.id())
    assert rx.len() == 2
    let next = rx.signal(10u64)
    assert rx.len() == 3 && next.id() == gone.id()
    let _ = sum.get(mut rx) { mut rx => keep.get(mut rx) + next.get(mut rx) }
    assert sum.runs() == 2 && sum.peek() == 11
    // Made and dropped a thousand times, the table does not grow.
    for i in 0..1000u64 {
        let s = rx.signal(i)
        rx.release(s.id())
    }
    assert rx.len() == 3 && rx.revs.len() == 4
}

test "a reactor owns only what it made" {
    let one = Reactor.named(1)
    let two = Reactor.named(2)
    let a = one.signal(1u64)
    let b = two.signal(1u64)
    assert one.owns(a.id()) && two.owns(b.id()) && !one.owns(b.id()) && !two.owns(a.id())
    let none: Signal<u64> = std.Default.default()
    assert !one.owns(none.id()) && !Reactor.new().owns(Id {})
    // Two that were given no name cannot be told apart: only a slot one never made is refused.
    let x = Reactor.new()
    let y = Reactor.new()
    let p = x.signal(1u64)
    assert !y.owns(p.id())
    let q = y.signal(1u64)
    assert y.owns(p.id()) && q.id() == p.id()
}

// The reactor and a memo live in the place the memo's function reads whole: they are taken
// out for the call and put back.
struct Whole { rx: Reactor, a: Signal<u64>, b: Signal<u64>, plain: u64, sum: Memo<u64> }

fn Whole.total(w: Whole, mut rx: Reactor) -> u64 { w.a.get(mut rx) + w.b.get(mut rx) + w.plain }

fn Whole.derive(mut w: Whole) {
    let rx = std.mem.take(mut w.rx)
    let sum = std.mem.take(mut w.sum)
    let _ = sum.get(mut rx) { mut rx => w.total(mut rx) }
    w.sum = move sum
    w.rx = move rx
}

test "a memo over the whole of the place that holds it and its reactor" {
    let rx = Reactor.new()
    let w = Whole { a: rx.signal(1), b: rx.signal(2), plain: 100, sum: rx.memo(0), rx }
    w.derive()
    assert w.sum.peek() == 103 && w.sum.fresh(w.rx)
    let _ = w.b.set(mut w.rx, 5)
    assert !w.sum.fresh(w.rx)
    w.derive()
    w.derive()
    assert w.sum.peek() == 106 && w.sum.runs() == 2
    // What is no signal is not heard: the memo stays as it was, and says it is fresh.
    w.plain = 200
    w.derive()
    assert w.sum.peek() == 106 && w.sum.fresh(w.rx)
}

test "a memo is its function recomputed, whatever was written" {
    verify.property(seed: 7, trials: 300) { mut t =>
        let rx = Reactor.new()
        let a = rx.signal(0u64)
        let b = rx.signal(0u64)
        let pick = rx.signal(false)
        let sum = rx.memo(0u64)
        let shown = rx.memo(0u64)
        let ok = true
        for step in 0..t.pick(24) {
            let v = t.pick(4)
            match t.pick(4) {
                0 => { let _ = a.set(mut rx, v) },
                1 => { let _ = b.set(mut rx, v) },
                2 => { let _ = pick.set(mut rx, v % 2 == 0) },
                _ => a.update(mut rx) { mut x => x = v },
            }
            let before = sum.runs() + shown.runs()
            let s = sum.get(mut rx) { mut rx => a.get(mut rx) + b.get(mut rx) }
            let _ = shown.get(mut rx) { mut rx => if pick.get(mut rx) { s.get(mut rx) } else { b.get(mut rx) } }
            let want: u64 = if pick.peek() { a.peek() + b.peek() } else { b.peek().to_owned() }
            ok = ok && shown.peek() == want && sum.peek() == a.peek() + b.peek() && sum.fresh(rx) && shown.fresh(rx)
            // Derived again with nothing written, nothing runs.
            let s2 = sum.get(mut rx) { mut rx => a.get(mut rx) + b.get(mut rx) }
            let _ = shown.get(mut rx) { mut rx => if pick.get(mut rx) { s2.get(mut rx) } else { b.get(mut rx) } }
            ok = ok && sum.runs() + shown.runs() <= before + 2
        }
        ok
    }
}

test "one value that differs always moves a stamp" {
    verify.property(seed: 11, trials: 500) { mut t =>
        let a = t.draw<u64>()
        let b = t.draw<u64>()
        let c = t.draw<u64>()
        let d = t.draw<u64>()
        let base = Stamp.new().u64(a).u64(b).u64(c)
        d == b || Stamp.new().u64(a).u64(d).u64(c) != base
    }
}
```

What each holds, with its inputs and what is expected:

1. **A memo runs once, again after a change, not on an equal write.** Ada, Lovelace, shout off.
   Before any derive: `full` not fresh, `peek` is the seed `""`. Derive: `shown` is
   "Ada Lovelace". Derive again: both ran once. `set("Ada")` returns false, derive: `full` ran once.
   `set("Grace")` true: `full` not fresh, **`shown` still says fresh** (the edge the README warns
   of). Derive: both ran twice, "Grace Lovelace", both fresh.
2. **An equal result stops there.** `word` "abc", "xyz", "wxyz"; `len` reads it, `wide` reads
   `len`. `len` runs 3 times (the first write is equal, but it is the first run), `wide` twice
   (3 then 3: not again; 4: again), `wide` true.
3. **A branch read only sometimes.** `on` false, `a` 1, `b` 10; the effect reads `on`, then `a`
   or `b`. Runs (10); `a` = 2: does not run; `on` = true: runs (2); `b` = 11: does not run;
   `a` = 3: runs (3). Seen: [10, 2, 3].
4. **An effect reads a lent memo as a signal.** Names Ada, Ada, Grace, Grace, derive after each,
   `as_signal`, the effect pushes it: ["Ada Lovelace", "Grace Lovelace"], 2 runs.
5. **An effect that reads nothing** runs once, never again.
6. **peek records nothing; nothing is recorded outside a function.** `tracking` false outside;
   a memo of `a.get + b.peek` has one dependency; `b` = 5 does not run it (still 3).
7. **A thousand reads, one dependency.** A loop of 1000 reading `a` and `b`: 5000, two dependencies.
8. **update and set.** Two updates move the revision by 2 (one of them changes nothing: `sort` of
   one row); `set` of an equal `Vec` false and no move; of another true and one move;
   `get_view` gives the length without a copy.
9. **A memo derived inside another's function.** `plus` = `double` + 1, `double` derived only
   inside `plus`. 5, 5, then `a` = 4: 9. Each ran twice. (This failed in the plan's shape.)
10. **An effect that writes what it read.** It adds 1 to `n` while `n < 2`; four calls: ran 3 times
    (0 to 1, 1 to 2, then one run that writes nothing), then rests; `n` is 2.
11. **A stamp moves exactly with its signals.** The same twice; the same after an equal write and
    its derive; the same after a write **until the memo is derived**; another after; another
    after `shout`; `stamp([])` is `Stamp.new().finish()`; the order of ids matters.
12. **A stamp of plain values.** Order (`1,2` and `2,1`); zeros count (`0`, `0,0`); string bounds
    (`"ab","c"` and `"a","bc"`), the empty string counts; 320.25 and 320.75; 0.0 and -0.0; 1.5
    and 1.25; true and false; -1 and 1; two `@derive(Hash)` values; the same input, the same stamp.
13. **Release.** `len` 3; after release 2; the next signal has the released id; the memo that read
    the released one runs once more and is right (11); 1000 made and released: `len` 3, the
    table 4 slots. `is_empty`.
14. **Owns.** Named 1 and 2: each owns its own only; a default signal and the default id are owned
    by none; two unnamed reactors: a slot the other never made is refused, one it made is not
    (the documented limit).
15. **A memo over the whole of its holder.** `Whole { rx, a, b, plain, sum }`, `std.mem.take` of
    the reactor and the memo around `get`: 103, fresh; `b` = 5: not fresh, derive twice: 106, 2
    runs; `plain` = 200 (no signal): still 106 and "fresh": the trap the README names.
16. **Property (verify, seed 7, 300 trials):** up to 24 random writes of 0..3 to `a`, `b`, `pick`
    (by `set` and by `update`); after each derive both memos equal their functions recomputed
    from `peek`s and both are fresh; derived again, nothing runs.
17. **Property (seed 11, 500 trials):** three random words, one replaced by another word: the
    stamp differs.

By hand, since a trap ends the test process (run once, do not commit them): a signal read and a
signal set through a reactor of another name, a memo's `get` and an effect's `run` with another
reactor, a default-made signal, and `as_signal` on a memo that is not fresh each print
`blood trap: requires_violation in rx:rx.<the function>` with `blood blame: caller <the test>`;
under `--release` too.

### pkg/flow/resource_tests.blood: two tests to append (as compiled)

```blood
test "a resource is due when never asked, stale, failed a while ago, or silent too long" {
    let s: i64 = 1000000000
    let every = 60 * s
    let retry = 10 * s
    let r = Resource<u64> {}
    // Never asked.
    assert r.due(100 * s, every, retry)
    // An ask is out: not again until it has been silent for `retry`.
    r.ask(100 * s)
    assert !r.due(100 * s, every, retry) && !r.due(110 * s - 1, every, retry) && r.due(110 * s, every, retry)
    // Its answer came: fresh for `every` from then.
    r.got(move 3, 105 * s)
    assert !r.due(105 * s, every, retry) && !r.due(165 * s - 1, every, retry) && r.due(165 * s, every, retry)
    // Refreshing keeps what it had and is an ask out.
    r.ask(165 * s)
    assert r.now == Loaded.Refreshing(3) && !r.due(170 * s, every, retry) && r.due(175 * s, every, retry)
    // Failed: again after `retry` from the failure, not `every`.
    r.fail("no answer", 168 * s)
    assert !r.due(168 * s, every, retry) && !r.due(178 * s - 1, every, retry) && r.due(178 * s, every, retry)
    // Asked again after a failure it is pending, and the answer makes it fresh again.
    r.ask(178 * s)
    assert r.pending() && !r.due(179 * s, every, retry)
    r.got(move 4, 180 * s)
    assert !r.due(239 * s, every, retry) && r.due(240 * s, every, retry)
}

test "due with no retry never asks twice while an ask is out, and a clock set back waits" {
    let r = Resource<u64> {}
    r.ask(50)
    assert !r.due(std.i64.MAX, 10, std.i64.MAX)
    r.got(move 1, 60)
    // The clock went back: it is not older than `every`.
    assert !r.due(20, 10, 5) && r.due(70, 10, 5)
    // `every` of 0 is always due once it is there; one held from a file is as old as its `came`.
    assert r.due(60, 0, 5)
    let kept = Resource<u64> { now: .Ready(7), asked: 1000, came: 1000 }
    assert !kept.due(1009, 10, 5) && kept.due(1010, 10, 5)
}
```

- **F1.** `every` 60 s, `retry` 10 s. Never asked: due. Asked at 100: not at 100, not at
  110 s - 1 ns, due at 110. Answer at 105: not at 105, not at 165 s - 1 ns, due at 165. Asked at
  165 (refreshing, value kept): not at 170, due at 175. Failed at 168: not at 168, not at
  178 s - 1 ns, due at 178. Asked at 178: pending, not due at 179. Answer at 180: not at 239,
  due at 240.
- **F2.** `retry` of `std.i64.MAX`: never due while an ask is out. A clock set back (now 20, came
  60): not due; due at 70. `every` 0: due at once. One built from a kept file
  (`Ready`, `came` 1000): not at 1009, due at 1010.

### How the app will use it (compiled in a consumer package; not for the repository)

```blood
@derive(Eq)
struct Tone { hue: u64, name: str }

// The reactor and its signals in one field, so the state that holds them keeps its defaults.
struct Live { r: rx.Reactor, dark: rx.Signal<bool>, copied: rx.Signal<str>, tone: rx.Signal<Tone>, paths: rx.Signal<Vec<str>> }

fn Live.new() -> Live {
    let r = rx.Reactor.new()
    Live { dark: r.signal(false), copied: r.signal(""), tone: r.signal(Tone { hue: 1, name: "red" }), paths: r.signal([]), r }
}

struct App { width: f32 = 320.0, live: Live = Live.new(), turns: u64 = 3 }

// update's side: a method writes a signal beside its reactor.
fn App.copied_text(mut a: App, text: str) { let _ = a.live.copied.set(mut a.live.r, text.clone()) }
fn App.know(mut a: App, path: str) { a.live.paths.update(mut a.live.r) { mut p => p.push(path.clone()) } }

// draw's side: the state read-only; a revision for a memoised subtree from signals and plain values.
fn turn_rev(a: App, from: u64, to: u64) -> u64 {
    let l = a.live
    rx.Stamp.new().revs(l.r, [l.dark.id(), l.copied.id(), l.paths.id()]).u64(from).u64(to).f32(a.width).finish()
}

test "a view's revision moves with the signals and plain values it names, and only then" {
    let a = App {}
    let r0 = turn_rev(a, 0, 2)
    assert turn_rev(a, 0, 2) == r0 && turn_rev(a, 0, 3) != r0
    a.copied_text("")
    assert turn_rev(a, 0, 2) == r0
    a.copied_text("hello")
    let r1 = turn_rev(a, 0, 2)
    assert r1 != r0 && a.live.copied.peek() == "hello"
    a.know("/tmp/x")
    let r2 = turn_rev(a, 0, 2)
    assert r2 != r1
    a.width = 320.5
    assert turn_rev(a, 0, 2) != r2
    let _ = a.live.tone.set(mut a.live.r, Tone { hue: 2, name: "blue" })
    assert turn_rev(a, 0, 2) != r2 && !a.live.dark.peek()
}

test "ask again by due: at launch, when stale, a while after a failure" {
    let s: i64 = 1000000000
    let facts = flow.Resource<u64> {}
    let asks: u64 = 0
    let now: i64 = 1000 * s
    while now < 1200 * s {
        if facts.due(now, 60 * s, 20 * s) {
            facts.ask(now)
            asks += 1
        }
        // The first answer fails two seconds on; the rest come.
        if facts.asked == now - 2 * s && facts.came == 0 {
            if asks == 1 { facts.fail("offline", now) } else { facts.got(move asks, now) }
        }
        now += s
    }
    // 1000 (never asked), 1022 (20 s after it failed at 1002), then every 60 s from each answer: 1084, 1146.
    assert asks == 4
}
```

- **18.** `App {}` with `live: Live = Live.new()`: the revision is the same twice; differs for
  another range; an equal write: the same; "hello": differs; a path pushed by `update`: differs;
  width 320 to 320.5: differs; a signal the stamp does not name: no move.
- **19.** A loop of 200 one-second steps over `due(now, 60 s, 20 s)`: asked at 1000 (never
  asked), 1022 (20 s after the failure at 1002), 1084 and 1146 (60 s after each answer): 4 asks.

## 5. Traps of the compiler met on the way

1. **A view that came through a closure.** `Memo.get` returning `view Signal<T> from { m }` was
   refused: "[access] rejected view_escapes: the result borrows param 2, which its `from` does
   not name", because the value `f` returned was stored in `m`. The fix is on the closure's
   type: `f: (mut Reactor) -> T from {}` (its result owns what it returns). Moving the work into
   a helper did not help; the clause did. Keep it on both `Memo.get` and `Memo.derive`.
2. **A call whose value is not used cannot end a function that returns nothing**: "this
   function's return type is `()` … discard it with `let _ = ...`". So the last memo of a
   derive function is `let _ = d.shown.get(mut r) { … }`, and `let _ = s.set(mut r, v)` where
   the answer is not wanted. The README shows it.
3. **`Vec.pop` fails `std.NotFound`** and must be handled: `r.spare.pop() ?? 0` (0 is no slot,
   slots being 1-based), and the frame is taken with `std.mem.take` and `truncate`.
4. **A const cannot hold an `Atomic`** (`invalid_const_expression`), and **`std.perf.now_ns()`
   makes a test refuse under `--engine vm`** ("host effects require native execution"): the two
   reasons a reactor cannot name itself (decision 8).
5. **`peek()` of a `Copy` value in a branch** is a `view u64`, not a `u64`:
   `if c { a.peek() + b.peek() } else { b.peek() }` is "expected `u64`, found `view u64`". In
   arithmetic and in `if a.peek() { … }` it is fine; where a value is wanted write
   `.to_owned()`. Likewise `peek().clone()` of a `str` is still a view: `.to_owned()`.
6. **A `mut` argument must be a place**: `Reactor.new().signal(1)` is refused; bind the reactor.
7. **`copy` and `clone` are reserved method names** (`reserved_copy`): no `fn App.copy`.
8. **Lint warns on a closure parameter that is not read** (`unused_closure_param`, a warning, so
   exit 1): an effect or memo that reads nothing writes `{ mut _r => … }`.
9. **A closure captures its whole root place** (the plan's 1.4, met again): an effect cannot read
   `c.d.label` while `c.said` and `c.r` are lent `mut`. Bind the read first
   (`let label = c.d.label.as_signal(c.r)`) or pass the fields to a function apart.
10. **A local may be named `rx`** (`let rx = rx.Reactor.new()` compiles) and then hides the
    package for the rest of the block, so `rx.Stamp.new()` no longer resolves. The README names
    the local `r`. (Inside the package's own tests, namespace `rx`, `rx` is just a local.)
11. **`@derive(Default)` on a generic struct is conditional**: `Memo<Tone>` with a `Tone` that has
    no default is made and used as usual; only `std.mem.take` of it is refused.
12. **`requires` may call a method with a loop** (`requires m.fresh(r)`): accepted by `check`,
    `test`, `--release` and the VM on 0.0.24.
13. **`str` passes where `[u8]` is wanted** (`std.hash.wyhash(x, 0)` compiles), so
    `std.bytes.of_str`, which copies, is never needed for hashing. `Stamp.str` uses `x.hash()`
    (`impl Hash for str`: no allocation).

## 6. Deliberately left out

- **Subscriptions, `batch`, `on`, `createRoot`, `onCleanup`, a scheduler.** Nothing runs on a
  write; a function runs when the app calls `get` or `run`.
- **Automatic tracking inside `draw`.** Not possible (read-only state; `col_rev` needs its `rev`
  first). `draw` peeks and stamps.
- **`Signal.touch`** (mark changed without a change), and a write that skips the comparison
  (`update` is that).
- **A memo with a stored function** (`fn(S, mut Reactor) -> T`, which Blood can store because it
  captures nothing): it would fix the function at creation, but a second memo could not be handed
  the first one's value, and one source parameter is not enough.
- **`Eq`, `Show`, `Hash`, `Json` on `Signal`, `Memo`, `Effect`, `Reactor`**: comparing two signals
  invites comparing a signal with itself by mistake, and a printed revision table helps no one.
  A state struct that derives them keeps its signals in a field of their own.
- **Failing functions** (`fails`): a closure passed to a call cannot name failures. Catch inside.
- **Unique reactor identity** (decision 8), **a transitive `fresh`** (a memo knows the ids it
  read, not their memos: assert every memo), **a guard against writing a signal inside a memo's
  function** (it works; the memo that read it runs once more next time; the README says don't).
- **In flow**: a timer, a retry policy with backoff or jitter (that is Blood's `schedule`), the
  last value kept across a failure (`Loaded.Failed` holds only why; unchanged), any change to
  `ask`, `got`, `fail`, `phase`.

## 7. The READMEs

One `blood` block in each, a whole program, compiled and run here (exit 0) each in turn as the `main.blood`
of a package whose manifest is
`Package { name: "demo", entry: "demo.main", deps: [Dep { name: "rx" }, Dep { name: "flow" }] }`.
Every other snippet in a README is fenced as `text`, so the gate (E2) compiles one block a file.

### pkg/rx/README.md

````markdown
# rx

Signals, memos and effects for Blood: the counterpart of Solid's reactive core. Depends on
nothing but `std`.

A signal is a value with a revision. A memo is a value derived from signals, computed again only
after one it read has changed. An effect is the same for a side effect. What a function reads is
recorded as it runs; you list no dependencies.

Two things differ from Solid, and both come from the language, where a stored closure cannot
capture anything:

- **Nothing runs on a write.** A write moves a revision. A memo's or an effect's function is
  handed over at the call (`m.get(mut r) { mut r => … }`, `e.run(mut r) { mut r => … }`) and
  runs then, if a revision it read has moved. So you call your derive function after each change
  (an app does it once, after `update`), and there is no `batch`.
- **Sources, derived values and the reactor are separate places at the call.** A memo is written
  while its function reads the sources, and a closure borrows the whole of what it names. Keep
  signals in one struct, memos in another, the `Reactor` beside them, and pass the three apart:
  `derive(c.src, mut c.d, mut c.r)`.

```blood
namespace demo

// The sources: plain values in signals.
pub struct Src { price: rx.Signal<u64>, qty: rx.Signal<u64>, coupon: rx.Signal<bool> }

// What is derived from them.
pub struct Derived { total: rx.Memo<u64>, label: rx.Memo<str> }

// Signals and memos are made where their reactor is made, and kept beside it.
pub struct Cart { r: rx.Reactor, src: Src, d: Derived, said: rx.Effect }

pub fn Cart.new() -> Cart {
    let r = rx.Reactor.new()
    let src = Src { price: r.signal(300), qty: r.signal(2), coupon: r.signal(false) }
    let d = Derived { total: r.memo(0), label: r.memo("") }
    Cart { r, src, d, said: rx.Effect.new() }
}

// Every derived value, in order: a memo's function runs on its first call and again only after
// a signal or memo it read has changed. Sources, derived values and the reactor are three
// places, since a memo is written while its function reads the sources.
pub fn derive(src: Src, mut d: Derived, mut r: rx.Reactor) {
    let total = d.total.get(mut r) { mut r => src.price.get(mut r) * src.qty.get(mut r) }
    let _ = d.label.get(mut r) { mut r =>
        let t = total.get(mut r)
        if src.coupon.get(mut r) { "${t - t / 10} with the coupon" } else { "$t" }
    }
}

pub fn main() -> u8 {
    let c = Cart.new()
    let lines: Vec<str> = []
    for step in 0..4u64 {
        // Writes: an equal value changes nothing.
        if step == 1 { let _ = c.src.qty.set(mut c.r, 3) }
        if step == 2 { let _ = c.src.qty.set(mut c.r, 3) }
        if step == 3 { let _ = c.src.coupon.set(mut c.r, true) }
        derive(c.src, mut c.d, mut c.r)
        // An effect runs once, then only after what it read has changed.
        let label = c.d.label.as_signal(c.r)
        let _ = c.said.run(mut c.r) { mut r => lines.push(label.get(mut r)) }
    }
    // 600, 900, 810 with the coupon: step 2 wrote an equal value, so nothing ran.
    if lines == ["600", "900", "810 with the coupon"] && c.d.total.runs() == 2 { 0 } else { 1 }
}
```

## What to know

- **One function per memo.** The function is given at each `get`; give the same one. Write each
  `get` once, inside your derive function.
- **Everything a memo or effect reads must be a signal or a memo.** A plain field that changes
  is not heard, and the memo still says it is fresh.
- **A memo's result is a signal you cannot write.** `get` returns it; read it in the next memo's
  function with `.get(mut r)` and it is a dependency. Derive memos in the order they read each
  other. Where a memo is only lent, `m.as_signal(r)` gives the same signal and traps if the memo
  is out of date.
- **A function that returns nothing cannot end on a value**: the last memo of a derive function
  is `let _ = d.label.get(mut r) { … }`.
- **In a view's `draw`** the state is read-only: read with `peek()`, and make the revision for
  `col_rev` or `row_rev` from what the subtree reads:
  `rx.Stamp.new().revs(a.r, [a.dark.id(), a.label.id()]).u64(index).f32(width).finish()`.
  A test asserts `fresh(r)` on **every** memo after `update`: a memo that reads another memo
  hears of a change only once that one is derived.
- **A memo that reads the whole of the struct holding it** is taken out for the call:

  ```text
  let r = std.mem.take(mut a.r)
  let slots = std.mem.take(mut a.slots)
  let _ = slots.get(mut r) { mut r => a.slots_now(mut r) }
  a.slots = move slots
  a.r = move r
  ```
- **Make signals where their reactor is made**, in one struct with one constructor, so the
  state around them keeps its field defaults (`live: Live = Live.new()`).
- **One Reactor a program.** With several, name them (`Reactor.named(2)`): a signal used with a
  reactor of another name traps at that call. Unnamed reactors cannot be told apart.
- **Do not keep a `.clone()` of a signal** (a second value under one revision), and do not write
  a signal inside a memo's function.
- **Name the local `r`, not `rx`**: a local `rx` hides the package for the rest of the block.

## Cost

A `Reactor` holds 16 bytes for each signal and memo alive at once. One that is dropped keeps its
slot until `r.release(s.id())` gives it to the next one made; revisions only go up, so a slot
used again can cost what read it one more run and never a stale value. A memo checks one number
for each thing it read; a signal read many times in one run is one of them.

A `Stamp` always differs when exactly one number, flag or revision in it differs. Strings and
hashed values pass through a 64-bit hash, and several values changing at once can give the same
stamp: each with a chance of 1 in 2^64.

## Names

| Solid | rx |
|---|---|
| `createSignal(v)` | `r.signal(v)` |
| `count()` | `count.get(mut r)`, or `get_view` to borrow |
| `setCount(v)` | `count.set(mut r, v)` (an equal value is no change) |
| `setList(l => …)` | `list.update(mut r) { mut l => … }` (always a change) |
| `untrack` | `peek()` |
| `createMemo(fn, init)` | `r.memo(init)`, then `m.get(mut r) { mut r => … }` |
| `createEffect(fn)` | `rx.Effect.new()`, then `e.run(mut r) { mut r => … }` |
| `batch`, `on`, `createRoot`, `onCleanup` | none: nothing runs on a write |
````

### pkg/flow/README.md: the section to add (the package has no README yet; E writes the rest)

````markdown
## Asking again: Resource.due

`r.due(now, every, retry)` says whether to ask for a resource again: it was never asked for; or
its answer is `every` old; or it failed `retry` ago; or an ask is out and has brought nothing for
`retry`. It replaces a pair of timestamps and a hand-written test at each place a value is
refreshed. Times are the caller's clock in nanoseconds, and 0 means never.

```blood
namespace demo

// A value fetched from elsewhere, asked for again when it is due: at the start, a minute after
// each answer, and ten seconds after a failure or an ask that brought nothing.
pub fn main() -> u8 {
    let s: i64 = 1000000000
    let prices = flow.Resource<u64> {}
    let asks: Vec<i64> = []
    let now = 1000 * s
    while now < 1090 * s {
        if prices.due(now, 60 * s, 10 * s) {
            prices.ask(now)
            asks.push(now / s)
        }
        // The answers, as the fetch would bring them: the first fails after two seconds, the
        // second never comes, the third comes after one.
        if asks.len() == 1 && now == 1002 * s { prices.fail("offline", now) }
        if asks.len() == 3 && now == 1023 * s { prices.got(move 42, now) }
        now += s
    }
    // Asked at the start, 10 s after the failure, 10 s into the silence, and 60 s after the answer.
    if asks == [1000, 1012, 1022, 1083] && prices.phase(now) == flow.Phase.Shown { 0 } else { 1 }
}
```

- Pass `std.i64.MAX` as `retry` to never ask twice while an ask is out.
- `ask` forgets when the last answer came until the next one comes, and a failure forgets the
  last value: keep what you still want to show.
- For retries with backoff or jitter use Blood's `schedule`; `due` only says whether a value is
  old enough to ask for again.
````

## 8. Tasks for the implementer, in order

Own `pkg/rx/**` and `pkg/flow/**` only. Work in your own worktree and branch, as PLAN.md 6 says.

1. Replace `pkg/rx/rx.blood` with section 3, byte for byte (the inline test W0 left goes).
   Leave `pkg/rx/package.blood` as it is.
2. Create `pkg/rx/rx_tests.blood` from section 4, byte for byte.
3. `blood test rx`: 17 pass. Then `blood test rx --engine vm` and
   `blood test rx --release`: the same.
4. In `pkg/flow/resource.blood` insert `Resource.due` (section 2) right before
   `Resource.pending`. Append the two tests of section 4 to `pkg/flow/resource_tests.blood`.
   `blood test flow`: 7 pass (5 there, 2 new).
5. Run the six trap checks of section 4 by hand in a scratch test file, see the six
   `requires_violation` lines, delete the file.
6. Write `pkg/rx/README.md` and `pkg/flow/README.md` from section 7 (for flow: a title, one line
   saying what the package holds as PLAN.md 1.2 lists it, then the section). Check each README's
   `blood` block as a program: in a scratch workspace, a package with the manifest of section 7
   and the block as `main.blood`; `blood check` and `blood run` exit 0.
7. `blood lint`: the only finding in your folders is the advice `unmarked_copy` on `rx.Signal`.
   Do not add `@derive(Copy)`. Report it to the coordinator with section 9's line for E; do not
   create `blood-lint.json` yourself (it is at the root, not yours).
8. The gate: `blood check`, `blood test`, `blood lint`, `blood build`, `sh pkg/check.sh`. The
   app does not use rx yet and `due` is an addition, so nothing of the app changes.
9. Commit only when the coordinator asks.

Make no design decision. If a line here does not compile on the tree you are given, stop and
report it with the compiler's words; do not change a signature.

## 9. For the other directions

- **E.** (1) Add `{ "affine": ["rx.Signal"] }` as `blood-lint.json` at the root and in the tree
  `pkg/check.sh` builds (and in the repository to be): with it the packages lint with 0 findings.
  (2) Each README has exactly one `blood` block, a whole program for a package that depends on
  `rx` and `flow`; the rest are `text` blocks. (3) `rx` has a test dependency on `verify`
  (`.Blood`), which a lock fetches. (4) The claims the README makes are tests 1 to 17.
- **F.** Section 1's F4 table and its three notes; F5's three facts (the `Live` field, the
  take-out for a memo over `App`, and that `Stamp` alone is its least step); `Stamp.f32` counts
  fractions of a width.
- **C.** `prim` cannot name `rx` (layers). `prim.Pans.stamp()` and `prim.Selection.stamp()` stay
  `u64`s that an app mixes in with `Stamp.u64`.
- **B, D.** Nothing. (`rx.Effect` and `ui.Effect` are different namespaces and never meet.)

## 10. What is not proved

- rx inside the app: no app file was changed, so the root gate was not run with rx in use, and
  no bench compares `Stamp` (two multiplies a word) with the app's `mix_word` (one) on the
  transcript; `view/view_perf_tests.blood` is the judge in F5.
- `from {}` on a closure's type and `requires` calling a method with a loop are used as 0.0.24
  accepts them; a later compiler may word them otherwise.
- The traps were seen by hand, not by a kept test.
