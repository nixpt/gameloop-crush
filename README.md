# gameloop

The loop and input plumbing for a terminal game, split in two:

- **`src/gameloop.crush`** — the pure core, **zero capabilities**. A scheduler
  is a map, input is a map, and time is an argument, so a game can be tested
  and replayed without a clock.
- **`runner/`** — the thin, impure half: the clock, the sleep, the writes and
  the line input, all behind hooks so a test can drive it with a fake clock.

```crush
import gameloop { scheduler, advance, scripted, parse_command, wasd, record, recorder }
import runner { run, line_source, restore_screen }

fn main() {
    let game = {
        "init": |opts| 0,
        "update": |score, action, dt| update_score(score, action),
        "render": |score| "score " + conv.to_str(score)
    }
    run(game, {"mode": "steps", "source": line_source(), "screen": true})
}
```

## The scheduler

Fixed timestep: the game advances in whole ticks, and a slow frame is caught up
rather than skipped.

```crush
let s = scheduler(16)            // ~60 ticks per second
let first = advance(s, now)      // only starts the clock: 0 updates, sleep 16
let tick = advance(first.s, now) // {"s", "updates", "sleep_ms", "behind"}
```

- `updates` is how many game steps are due this frame.
- `sleep_ms` is how long to wait for the next tick (never more than one tick).
- A stall longer than `max_catchup` ticks (five by default, `with_catchup(s, n)`
  to change) runs the cap and resyncs the clock instead of replaying the whole
  stall.
- `frame(s)` counts rendered frames, `fps(s)` averages ticks per second.

A clock that goes backwards is ignored, not compensated for.

## Input

A **key map** is a map from a key name to an action. The key names are the
browser-style ones (`Enter`, `Escape`, `ArrowUp`, `ArrowDown`, `ArrowLeft`,
`ArrowRight`, single letters) so that a future `term.read_key` and the `ui.*`
nodes can share one vocabulary with the browser side. `wasd()`, `hjkl()` and
`arrows()` all name the same actions, and `combined([...])` stacks maps with the
later one winning.

```crush
parse_command("  W ", wasd())            // "up"
parse_command("ArrowUp", arrows())       // "up"
parse_command("escape", wasd())          // "quit" — matching ignores case
parse_command("x", wasd())               // "" — nothing to do
```

`Enter` repeats (the action `"repeat"`, which a game can treat as "no new
direction"), `Escape` and `q` quit, `p` pauses.

### Non-blocking keys

There is no `term.read_key` yet (crush-ast#636), but the runner has both input
contracts and they are tested with fakes:

- `read_line`, the default, blocks until a line arrives, so a frame cannot be
  drawn while it waits.
- `keys` is a **poll**: every pass of the loop it returns one key name, or a
  non-string (`null`) when nothing was pressed. A polled loop never blocks.

```crush
// "ArrowUp" when a key is waiting, null when nothing was pressed.
run(game, {"mode": "animated", "keys": key_poll})
```

What a `null` poll does depends on the mode:

- `"animated"`: the frame happens anyway — due ticks run and the game draws, so
  the screen stays alive while the player decides.
- `"steps"`: nothing to move, so no update and no draw; the loop waits
  `tick_ms` and polls again. An idle keyboard costs one sleep per frame, not a
  spin.

A polled run has no end of input to discover — a terminal is still there when
nobody is typing — so it stops on a `"quit"` action or `max_updates`. Key names
are trimmed and matched case-insensitively, so a poll hands over `"ArrowUp"`
and the key map does the rest.

An **input source** is a map, and `next_input(src)` returns the next line plus
the source after it:

- `scripted(["w", "s"])` — lines a player or a test would have typed; `done`
  once they run out.
- `scripted_loop(["w"])` — the same, wrapped.
- `none_source()` — never done, always `""`: an AI game's source.
- The runner adds `line_source()`, which reads `io.read_line` and treats a
  `null` (end of input) as done.

`done` is the whole quit protocol: when a source is done, the runner stops.

## Replay

```crush
let rec = recorder()
record(rec, tick, action)
replay(game, state, recorded_actions(rec), dt)   // the same state, from the same seed
```

Because the update function is deterministic and time arrives as `dt`, replaying
a recording from the same initial state gives the same final state.

## The runner

`runner/src/runner.crush` is the only part that touches the clock or the
screen. `run(game, opts)` takes a game map (`init` / `update` / `render`
closures) and options:

| option | default | meaning |
| --- | --- | --- |
| `mode` | `"animated"` | `"animated"` follows the clock; `"steps"` runs one update per input line |
| `tick_ms` | `16` | fixed timestep |
| `source` | `none_source()` | where lines come from |
| `keys` | none (blocking line input) | a poll: one key name, or `null` when nothing was pressed |
| `key_map` | `wasd()` | lines → actions |
| `max_updates` | `0` (no cap) | stop after this many updates |
| `restore` | `true` | write the restore sequence on the way out |
| `screen` | `false` | enter the alt screen and hide the cursor at the start |
| `fast` | `false` | do not sleep (tests, replays) |
| `draw_first` | `false` | draw the game as it opens, before any input (a start screen) |
| `clock`, `wait`, `write`, `read_line`, `keys` | the real `time`/`io` calls | hooks |

`"quit"` and `"pause"` are handled by the runner, not the game. An input waits
for the next update, so a frame that runs zero ticks does not swallow the key
the player just pressed; the latest input wins.

On the way out the runner writes `restore_screen()` — show the cursor, leave the
alternate screen — whenever `restore` is on.

The runner exits when the source is done (a closed stdin, an exhausted script),
when a `quit` action arrives, or when `max_updates` is reached.

## The input limit (crush-ast#636)

Crush 0.13 has no single-key input, no raw mode, no non-blocking read and no
terminal size. A game therefore either plays itself or reads one line per move,
with Enter. `arrows()` maps arrow *words* because a pasted arrow key is an
escape sequence, not a line, and `"steps"` mode is the only interactive mode
there can be until the runtime grows a key source. When it does, a key source
implements the same `next_input` contract and the loop does not change.

## Buffering

`crush-pkg run` does not flush stdout until a newline or program exit
(crush-ast `crates/crush-pkg/src/runners.rs`), so a frame written with
`io.write` and no trailing newline can sit in the buffer while `time.sleep`
runs. A game's animated frames are cursor moves (a trailing newline would
scroll the terminal), so run animated modes with `crush run -L <src dirs>`
until the runtime grows a flush (crush-ast#636); plain frames should end in a
newline.

## Tests

```sh
./run-tests.sh
```

Capability audit of the pure core, 19 cases with crush-test v0.1.1 (scheduler
edge cases, key maps, sources, replay, and the runner driven by a fake clock
and a write collector), and `crush-pkg check` for the core, the runner and the
tests. Everything runs under the default step quota.

MIT or Apache-2.0, at your option.
