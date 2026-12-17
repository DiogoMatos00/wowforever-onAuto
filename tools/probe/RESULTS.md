# OnAutoProbe results

Fill in each blank. Paste the probe's chat lines where useful.

## C9: Interface number
- Interface printed at load: ______

## C1: auto-run
- Hook lines for the Toggle Autorun key: ______
- Hook lines for Num Lock: ______
- Hook lines for the default mouse binding (if any): ______
- Hook lines for gamepad auto-run: ______
- While auto-running, does it stop, and which lines appear, for:
  - forward: ______
  - back: ______
  - strafe: ______
  - jump: ______
  - both mouse buttons: ______
  - click-to-move: ______
  - mount: ______
  - die: ______
  - taxi: ______
  - loading screen: ______

## C2: auto-run into a wall
- Does PLAYER_STOPPED_MOVING fire at a wall? ______
- While stunned: ______
- While rooted: ______

## C3: follow
- `/follow` a party member, AUTOFOLLOW_BEGIN with their name? ______
- Does AUTOFOLLOW_END fire when you break follow by:
  - moving: ______
  - distance: ______
  - leader takes a taxi: ______
  - zone change: ______
  - combat: ______

## C4: after /reload
- While following: ______
- While auto-running: ______
- While walking: ______

## C6: speed (current / run values for each)
- Walking: ______
- Running on foot: ______
- Mounted: ______
- Swimming: ______
- Moving backwards: ______
- With a speed buff: ______
- With a snare: ______
- Does run speed stay normal while walk mode is on? ______

## C7: hidden values (are the values secret?)
- In combat: ______
- In a dungeon: ______
- In a battleground: ______

## C8: Run/Walk
- Does the ToggleRun line appear for `/`? ______
- ... for the gamepad walk toggle? ______
- Walk mode still on after /reload? ______
- Walk mode still on after relog? ______

## C5: Edit Mode
- EditMode.Enter line appears? ______
- EditMode.Exit line appears? ______

## Taint
- `Logs\taint.log` lines naming OnAutoProbe: ______
- "Interface action failed because of an AddOn" seen? ______

## 11: performance tooling (`/probe perf`)
- C_AddOnProfiler.IsEnabled(): ______
- Do the memory calls return numbers? ______
- Do the RecentAverageTime and PeakTime metrics return numbers? ______
- Any `missing:` lines: ______
