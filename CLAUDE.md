# cadence

Interlace, pulldown and every way a deinterlacer gets it wrong, as an FFGL
**effect** for Resolume Arena/Avenue. C++17 + GLSL 4.10, CMake MODULE → universal
`.bundle` (macOS) + Windows `.dll`. MIT.

Read `AGENTS.md` before changing the field arithmetic, the presentation rule or
the inverse telecine.

## Commands (CMake)
- Configure: `cmake -B build -DCMAKE_BUILD_TYPE=Release`
- Fast dev build: add `-DCMAKE_OSX_ARCHITECTURES=arm64`
- Universal (what ships, and what `verify.sh` builds): `cmake -B build-universal -DCMAKE_BUILD_TYPE=Release`
- Build: `cmake --build build`
- Install to Resolume: `cmake --install build` (into `~/Documents/Resolume Arena/Extra Effects`)
- Render a frame offline: `./build/cdtest --out /tmp/frame.png --size 1280x720`
- Just the test card: `./build/cdtest --card /tmp/card.png`
- List parameters, with kind and default: `./build/cdtest --list`
- Set a control: `--set "Mode=4" --set "Motion Threshold=0.3"` (repeatable, by display name)
- Feed the audio input a click train: `--tone`
- Raw frames in, raw frames out (what the video pipeline uses):
  `ffmpeg -i in.mov -f rawvideo -pix_fmt rgba - | ./build/cdtest --pipe --width 1920 --height 1080 [--script cues.txt] | ffmpeg -f rawvideo -pix_fmt rgba -s 1920x1080 -i - out.mov`
- `--script` cue sheet for `--pipe`: `frame  Parameter Name  value` lines, held
  before the first key and after the last, linearly interpolated between — the
  same format tinseltest, octest and phtest read. **An option parameter
  interpolates**, so a Weave→Adaptive cue passes through Bob, Bob Linear and
  Blend; key one frame apart to cut. A name that is not a parameter is refused
  before a frame is read, rather than silently doing nothing.
- `--pipe` writes the video on stdout and nothing else: every message goes to
  stderr, because one stray line in stdout is a torn frame for the rest of the
  reel. Its clock is synthetic and driven by the frame index — a stall in ffmpeg
  upstream must not show up in the reel as the cadence speeding up.

## Verify
- Everything, from a fresh universal build: `tools/verify.sh` (~15 s; 31 checks,
  28 without oxbow built beside the checkout)
- Weave combs by exactly v: `./build/cdtest --comb`
- Bob bounces a line: `./build/cdtest --bob`
- 2:3 emits A A B B B C C D D D: `./build/cdtest --pattern`
- Adaptive 0 is Bob Linear, 1 is Weave: `./build/cdtest --adaptive`
- Swapped field order stutters: `./build/cdtest --swap`
- The inverse telecine locks, mis-locks and re-locks: `./build/cdtest --lock`
- A resize clears the ring: `./build/cdtest --ring`
- The host's GL state comes back as it was: `./build/cdtest --glstate`
- Transparent input stays transparent, Fields included: `./build/cdtest --alpha`
- A constructor takes microseconds, the first included: `./build/cdtest --construct`
  (must run in a fresh process: it times the first construction)
- Any claim with every frame drawn N times at one host time, as Resolume does:
  add `--repeat N`. `verify.sh` runs comb, bob, pattern, swap, lock and ring
  with `--repeat 3`, and renders 11 looks once and three times and compares
  them byte for byte.
- No dead controls: `python3 tools/sweep.py`
- The browser demo runs the plugin's own GLSL: `python3 demo/tools/check_shaders.py`
- Render cost: `./build/cdtest --bench` (0.52 ms/frame at 1080p, 2.13 at 4K on
  2026-11-28; macOS harness only — nothing has been timed in a host)
- Resolume's preset menu: `verify.sh` runs the preset kit's `build . --check`
  (skipped, and said so, without `~/Projects/infrastructure/stoatworks-backend`)
- What a host sees: `../oxbow/build/oxbow probe build-universal/Cadence.bundle`
- Windows x64: cross-compiled in the Parallels guest (`cmake -A x64`, vcpkg
  `x64-windows-static-md`); the DLL that Arena loaded was 374,272 B and
  `dumpbin /EXPORTS` shows `plugMain`. `oxbow selftest` there: 120 frames, gl
  error 0x0, PASS, 921,600 of 921,600 pixels lit.

## Notes
- **A field is a slice of TIME, not just a slice of lines.** Field `k` carries
  the source frame current at the middle of its own field period. Every cadence
  is that one rule with different rates — `Pulldown.h`.
- **The CPU decides which frames, the GPU decides which pixels.** Frame
  selection is by time out of a ring; all field maths is integer row parity in
  the composite shader. Nothing samples *between* two rows, because two rows are
  two different fields — every field read is a `texelFetch`.
- **The deinterlacer is a field late, on purpose.** It consumes fields in pairs
  and only starts a pair once both fields are in, which is what a real one does.
  The pair at field K is `(K-1, K)` when K is odd and `(K-2, K-1)` when it is
  even.
- **Swap Field Order is invisible under Weave** and that is correct: a weave
  uses both fields of the pair and does not care which came first. It shows up
  the moment a mode displays one field at a time.
- **Combing is exactly measurable.** Two fields of one film frame carry the same
  input frame, so a woven pair whose two source serials differ IS combed. That
  is what `--lock` counts; no edge detection is involved.
- **Lock Time is monotonic in re-locks, not in combed frames.** A lock too slow
  to converge is frozen, and a frozen lock is right by accident about two frames
  in five — so it can comb *fewer* frames than a detector that is tracking. See
  AGENTS.md.
- All ranged host parameters are 0..1 and mapped in `Controls.cpp`.
  `SetParamInfo` clamps a STANDARD default into 0..1 before `SetParamRange`
  could widen it.
- Override `SetTextParameter` to return `FF_SUCCESS` for the About block, or no
  host can instantiate the plugin at all.
- `ScopedFBOBinding` does not restore the viewport. Capture `GL_VIEWPORT` at the
  top of `ProcessOpenGL` and restore it before the composite — the 16×1 reduce
  buffer would otherwise leak into it.
- Every `ffglex::Scoped*` binding **clears to 0** on scope exit rather than
  restoring, so every `Ensure()` happens before anything binds a texture.
- ☠️ **A draw is not a frame.** Resolume draws each instant two or three times
  (preview, output, thumbnails) with the same `SetTime`. A draw whose host time
  moved less than `kRepeatSeconds` (0.5 ms) is a repeat: it re-presents the
  fields in hand and calls nothing in `advance()` — no ring slot, no field, no
  clock step, no audio. More than `kMaxRepeats` (8) in a row is a stopped clock
  and counts again. Before v0.1.1 every draw was a field, so Weave paired two
  copies of one picture and the default look never combed in Resolume. Every
  check has to pass with `--repeat 3`.
- ☠️ **Hand the host its GL state back.** `ScopedSamplerActivation` resets the
  active unit to 0 on exit, so interleaved `ScopedSamplerActivation` /
  `Scoped2DTextureBinding` pairs unbind unit 0 instead of their own and leave a
  ring slot bound on unit 1. Use the local `UnitTexture`, which unbinds its own
  unit. Don't touch `GL_PACK_ALIGNMENT` (one 16×1 row needs none), and
  `PassBuffer::Clear` saves and restores the clear colour. `cdtest --glstate`
  checks all of it.
- ☠️ **Where the input is transparent the output is (0,0,0,0).** Resolume hands
  an effect premultiplied alpha. Display: Fields paints its black lines at the
  alpha of the field's own neighbouring line, not opaque. `cdtest --alpha`.
- ☠️ **Nothing slow, and no shell, in the constructor.** Arena 7.29 builds an
  instance while it deinitialises the old plugin on another thread, and the
  SDK's `instantiateGL` reads its prototype again after the constructor returns;
  a slow constructor is the window it gets deleted in. `diag::init()` is in
  `InitGL`, and the log folder is made with `mkdir(2)`, never `std::system`.
  The one exception is the preset installer's first run (see *Presets*).
- ☠️ **A parameter name is at most 16 characters.** FFGL cuts it there, and
  Resolume keeps a control by name: "Adaptive Threshold" was only ever
  "Adaptive Thresho" to Arena, REST, Companion and OSC. Renaming a control to
  fix that resets its value in every saved composition.
- `FFGLFBO::Release()` leaks the colour texture; `PassBuffer::Destroy()` deletes
  it first.
- `FFGLScopedFBOBinding.h` is not in `FFGLSDK.h`; include it by hand.
- `patch`, `sample`, `input`, `output`, `filter`, `common`, `active`, `half`,
  `layout` and `flat` are GLSL reserved words. A shader that will not compile is
  "the effect does nothing" plus a line in the diagnostics log.
- Parameter names must be unique — `--set` and the sweep find them by name.
- macOS build must be universal. Verify with `lipo`, never the build log.
- FFGL id is `CD01`.

## Presets in Resolume's own menu

Six Arena-native presets (Bob Bounce, Field Blend Ghosting, Swapped Field
Order, 2-3 Judder, Inverse Telecine Mis-lock, CRT Fields), written by the plugin
into `Documents/Resolume <Edition>/Presets/Video Effects/SW Cadence/`. There is
no Preset control, so **`presets/arena.json` is written by hand** and is the
source; there is no table tool.

- Workflow: edit `presets/arena.json` →
  `python3 ~/Projects/infrastructure/stoatworks-backend/resolume-presets/arena_presets.py build .`
  → rebuild → restart Arena (it reads the folder once, at startup) →
  `arena_presets.py check .` against it. `verify.sh` runs `build . --check`.
- `keep`: Field Order, Break On Onset, Audio, Show Decision, Mix and Arena's
  Opacity. Every preset writes every other control, so applying one gives the
  same look whatever the effect was doing. The default look (Split, Weave) is
  deliberately not a preset: Arena's reset gives it.
- Swapped Field Order is paired with Bob because a swap does nothing under
  Weave. Inverse Telecine Mis-lock is Cadence Break at Break Interval 0.3 into
  Inverse Telecine.
- `arena.json` names controls by display name, as Arena does. Rename a control
  and the presets have to be rebuilt with it.
- `source/ArenaPresets.{h,cpp}` and `cmake/ArenaPresets.cmake` are **vendored**
  from `stoatworks-backend/resolume-presets`; fix the master and re-run its
  `sync.sh`. The installer runs once per process from the constructor (Arena
  lists presets after the SDK's prototype instance, so `InitGL` is too late),
  only inside Arena or Avenue, never deletes, never overwrites a file it didn't
  write, keeps user edits and deletions via a ledger in
  `~/Library/Application Support/Stoatworks/arena-presets/` (`%APPDATA%\Stoatworks\arena-presets\`),
  and is off with `STOATWORKS_ARENA_PRESETS=off`. `presetLog` calls
  `diag::init()` itself because that first constructor comes before any `InitGL`.
- Checked on macOS in Arena 7.29 on 2026-11-28: all six listed and applied
  exactly. Windows: in Arena 7.27.1 in a virtual machine with no graphics card, the CI build loads with all 20 controls as they should be, draws, and lists all six presets, each recalling exactly.

## Browser demo

`demo/` is a static page at **cadence-demo.stoatworks-labs.com**
(`wrangler.toml`, a static-assets-only Worker — no build step, no Pages).
`.github/workflows/deploy.yml` deploys it on every push to `main` that touches
more than docs; `cf-run npx wrangler deploy` from the repo root still works by
hand. v0.1.1 changed `demo/plugin.js` (the Fields alpha and the Motion Threshold
name), so the page is stale until that lands on `main`.

- `demo/vendor/` is vendored from
  `infrastructure/stoatworks-backend/resolume-demo/kit/` and is **not** a place
  to edit. Re-sync with
  `~/Projects/infrastructure/stoatworks-backend/resolume-demo/sync.sh cadence`
  and confirm it says `synced cadence` rather than skipping.
- The five shader constants in `demo/plugin.js` are `source/Shaders.cpp`
  verbatim, and `demo/tools/check_shaders.py` (run by `verify.sh`) fails on a
  single character of drift.
- **Everything else in `demo/plugin.js` is a hand port** of `Controls.cpp`,
  `Pulldown.cpp` and the ring/field/presentation half of
  `Cadence::ProcessOpenGL`, and **nothing checks it but a reader.** Change the
  field arithmetic in C++ and it has to be changed there too.
- The repeat-draw guard is not ported: a browser draws each frame once.
- The page's presets are the page's own. Its "differences" list still says the
  plugin ships no factory presets, which stopped being true in v0.1.1 (the
  plugin now has six in Resolume's menu); the page doesn't mirror them.
- Absent from the page and said so on it: `Break On Onset` and the `Audio`
  buffer (a browser has no Resolume FFT parameter), and the host-clock-unit half
  of `Clock.cpp`. Inverse Telecine **is** there, diff and reduce passes and all,
  which is why the page declares `needFloat` — the detector reads RGBA32F back.
- The page draws its own moving bar over the clip before handing it to the
  plugin, for the same reason the harness's card moves: on a still picture every
  mode collapses to the input. That pass is the page's, not the plugin's, and is
  deliberately not in `check_shaders.py`'s table.
- Verify a deploy **by content, never by status code** — a stale page answers a
  cheerful 200.

## In a real host
- Registered, loaded and instantiated in **Resolume Arena 7.27.1** (build 15990)
  on Windows, 2026-09-21 (v0.1.0), with the shaders compiling — on **Mesa
  llvmpipe**, a software rasteriser, on a machine with no GPU.
- v0.1.1, a local build, in **Arena 7.29 on macOS**, 2026-11-28: it wrote its six
  presets at Arena's start and `arena_presets.py check` passed. With a still card
  playing under it (`shots --picture`) it ran on the Apple M4 Max (`GL vendor` and
  `initialised` in the diag log) and CRT Fields drew its field lines; the motion
  looks show the card unchanged, as they must on a still. A first contact sheet
  shot with no clip under the effect was black and the log had no `GL vendor`
  line: an effect with nothing playing under it is never drawn.
- v0.1.1 on Windows: in Arena 7.27.1 in a virtual machine with no graphics card, the CI build loads with all 20 controls as they should be, draws, and lists all six presets, each recalling exactly.
- Arena lists it under its `idstring` `CD01`. On 7.27.1 its add-effect REST
  endpoint returned 200 without adding anything, so it was instantiated from
  Arena's own effects browser; on 7.29 the preset kit adds effects through REST
  (`/composition/layers/N/effects/video/add`). See AGENTS.md.
- **The host clock is in milliseconds under Arena and seconds under oxbow.**
- An ssh session on Windows has no desktop; Arena has to be started through the
  session-1 scheduled-task wrapper. See AGENTS.md.

## Not done yet
- **Never watched combing moving video in Resolume**: the Arena 7.29 run on macOS
  was over a still card.
- No frame timing in any host; no long session or composition save/reload in
  the host; no real audio in the host.
- Below 24 fps every frame counts as a jump in time, so Break On Onset can't
  fire and the telecine clock runs slow. Known, not
  fixed in v0.1.1.
- No OpenFX port, no user guide.
- `ATTRIBUTIONS.md` is still a provisional hand copy — `sync-attributions.py`
  does not know this repo. `source/StoatworksAbout.h` is generated by
  `sync-about.py` now; do not hand-edit it.
- `ci.yml` is macOS-only. Windows is built only by the release workflow, on a
  tag, and that build has never been in front of Arena.

## Diagnostics

`source/Diag.{h,cpp}` — log file only, no crash handler (this runs inside
Resolume), no bundle command. It records which shader failed to compile, the GL
vendor/renderer/version, a ring that could not be allocated, the host's clock
unit at frame 60, and one `arena presets:` line when the installer does any
work. The log opens at the first `InitGL` (or the installer's first line,
whichever comes first), not in the constructor; `CADENCE_LOG_DIR` moves it.

    ~/Library/Logs/cadence/cadence.YYYY-MM-DD.log     (macOS)
    %LOCALAPPDATA%\cadence\logs\cadence.YYYY-MM-DD.log     (Windows)

On the 2026-09-21 Windows run that log is the proof of instantiation: `plugin
loaded build=<stamp>`, then the GL vendor/renderer line and `initialised`. From
v0.1.1 `plugin loaded` alone proves only that something constructed it (the
installer opens the log); `GL vendor` and `initialised` are the proof it
reached `InitGL`.
