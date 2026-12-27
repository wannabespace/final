# flow

State that comes from outside or moves in time, for Blood: resources and suspense (`Resource`,
`Phase`), child processes run off the frame loop (`Jobs`), small kept files (`Kept`) and stepped
motion (`Beats`). Depends on nothing but `std`.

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
