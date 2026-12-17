# Contributing to OnAuto

OnAuto is a small addon for World of Warcraft: Forever. Performance comes first: it must cost nothing while idle.

## Tools

Lua 5.1 (the version the game runs), luacheck and busted. On Debian:

```sh
sudo apt install lua5.1 lua-check lua-busted
```

Nothing here ships in the addon. The configuration lives in `.luacheckrc` and `.busted`, the test helpers in `spec/support/wow.lua`, and the performance check in `scripts/check-perf.sh`.

## Commands

Run from the repository root:

```sh
luacheck .                       # lint everything
busted                           # run every spec in spec/
scripts/check-perf.sh            # fail if OnUpdate is used in addon files
```

Single-file forms:

```sh
luacheck Core.lua
busted spec/<name>_spec.lua
```

Test only what a change touches while you work: lint the files you edited and run the specs for them. Run the full set (`luacheck .`, `busted`, `scripts/check-perf.sh`) before opening a PR.

`.luacheckrc` lists the WoW API the addon uses (`read_globals`). When a feature uses a new API function, add it there so luacheck keeps catching typos in API names.

## Writing a spec

Specs live in `spec/` and are named `<name>_spec.lua`. Only pure logic is unit tested. Frames, events and anything visual are tested in game.

`spec/support/wow.lua` gives you:

- `loadAddonFile(path, ns)` runs an addon file the way the game does, passing the addon name and the shared table (`local addonName, ns = ...`). It returns `ns`.
- Minimal stubs for `CreateFrame`, `C_Timer`, `hooksecurefunc`, `print` and `issecretvalue` (always false). They are enough for files whose top level only defines functions.
- `assertNoAllocations(fn, n)` calls `fn` once to warm up, then `n` more times (default 100) with the garbage collector stopped. It fails if memory grew, and always restarts the collector.

```lua
local wow = require("spec.support.wow")

describe("Add", function()
    local ns = wow.loadAddonFile("spec/fixtures/sample_addon.lua", {})

    it("adds two numbers", function()
        assert.equals(5, ns.Add(2, 3))
    end)

    it("does not allocate on repeated calls", function()
        wow.assertNoAllocations(function() ns.Add(2, 3) end, 100)
    end)
end)
```

## Performance rules

- No `OnUpdate` handlers in addon files. `scripts/check-perf.sh` fails on them (tools, specs and scripts are exempt).
- No timers or tickers while idle. Do work in response to events.
- No allocation when the state has not changed: no new tables, closures or concatenated strings on repeated calls. Cover hot paths with `assertNoAllocations`.

## Libraries

None. Do not add or embed libraries (Ace3, LibStub and the like).

## WoW API

Check every WoW API function against the Forever client (`/api`, `/dump`) or Blizzard's Forever UI source before using it. Do not name a function in code or comments as fact until it has been checked, and mark any call that has not been verified yet.

## Pull requests

- One issue, one branch, one PR to `main`.
- Name the branch `<type>/<issue>-<short-name>` and write commits as `type(scope): summary (#<issue>)`.
- Fill in the PR template. Every PR includes an in-game test procedure: the steps to run in the client, including an in-combat check where it matters, and what you expect to see.
- Lint and tests must pass before you open the PR.
