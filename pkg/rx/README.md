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
  other: a result equal to the last then moves nothing that read it. A `get` nested inside
  another memo's function works, but hands that one everything the inner one read, so it runs
  for an equal result too. Where a memo is only lent, `m.as_signal(r)` gives the same signal and traps if the memo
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
used again can cost what read it one more run and never a stale value. Release a signal once, as
you drop it, and forget its id: after the slot is used again the old id names the new signal. A memo checks one number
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
