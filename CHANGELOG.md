# Changelog

## [0.1.1] - 2026-12-27

- docs(examples): keys.crush needs crush-run 0.14 or later
- feat(runner): real keys from the terminal: term_keys, term_raw, ctrl+c quits


## [0.1.0] — 2026-12-03

First release: a fixed-timestep game loop, split into a pure core and a thin
runner.

- Scheduler: `scheduler`, `with_catchup`, `advance` (updates due, sleep, clock
  resync after a long stall, backwards clocks ignored), `frame`, `fps`.
- Input: `wasd`/`hjkl`/`arrows` key maps, `combined`, `parse_command`, and
  scripted / looping / none input sources with a `done` contract. Key names are
  the browser-style ones (`Enter`, `Escape`, `ArrowUp`, ...) so a future
  `term.read_key` and `ui.*` can share them; matching ignores case. The runner's
  `read_line` hook already accepts such a key source, so wiring one in later is
  a single option (tested with a fake key reader). A `keys` poll is the
  non-blocking half: `null` means nothing was pressed, animated mode still
  steps and draws, and steps mode sleeps a tick instead of spinning.
- Games as `{init, update, render}` closures; `step_game`, `render_game`,
  `init_game`, and `recorder`/`record`/`replay` for deterministic replays.
- `runner` capsule: `run(game, opts)` with animated and steps modes, pause and
  quit, a pending input that survives a zero-tick frame, `draw_first` for a
  game that opens on a start screen (steps mode reads before it draws), and the
  screen restore on the way out. Clock, sleep, write and read are hooks, so
  tests drive it with a fake clock and a write collector.
- The pure core uses no capabilities (`crush-pkg check` reports none); the
  runner's clock/io calls are optional grants.
- 24 tests, all under the default step quota.
