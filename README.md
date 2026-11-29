# Cadence

> **AI-assisted project.** This codebase was created with [Claude](https://claude.com/claude-code)
> (Anthropic), directed and reviewed by a human author. The field arithmetic is
> checked numerically by an offline harness that drives the real plugin class in
> a headless GL context. A bar moving v pixels a frame combs by **exactly v on
> every row** (1,980 rows per speed, largest error 0 px), the motion-adaptive mode
> collapses to Bob Linear and to Weave at its two extremes **byte for byte** (0 of
> 2,995,200 bytes differ), and the 2:3 pattern is read back out of the picture
> rather than checked against a second copy of the rule (see [Status](#status)). It
> **has** been registered, loaded and instantiated in **Resolume Arena 7.27.1 on
> Windows**, with its shaders compiling, but on a **software rasteriser**, not a GPU.
> v0.1.1 has run in **Arena 7.29 on macOS** on an Apple GPU, where its six presets
> install, list and apply exactly, but only over a still picture: nobody has yet
> watched it comb moving video in Resolume. v0.1.1 on Windows: in Arena 7.27.1 in a virtual machine with no graphics card, the CI build loads with all 20 controls as they should be, draws, and lists all six presets, each recalling exactly.
> Check it in your own rig before you trust it in a show.

Interlace, pulldown, and every way a deinterlacer gets it wrong, as an FFGL
effect for [Resolume](https://resolume.com) Arena and Avenue. All the artefacts
broadcast engineers spent years stamping out, put back on purpose.

The [project page](https://stoatworks-labs.com/software/cadence/) has the downloads and the video.

![A weave on moving material: the disc and the bar each in two places at once, one field period apart](docs/hero.png)

*Weave on a 30i stream built from the harness's own moving test card. The disc
and the bar are each in two places at once: their two fields are 1/60 s apart,
and a weave shows both. The grating top-left is twittering. Rendered by `cdtest`
rather than captured from Resolume.*

## Watch it

[![Cadence — interlace, pulldown and bad deinterlacing](docs/video-thumb.png)](https://www.youtube.com/watch?v=iJNUAEDmrjA)

[**Cadence — interlace, pulldown and bad deinterlacing**](https://www.youtube.com/watch?v=iJNUAEDmrjA)
(53 seconds). Combing under Weave, the bob bounce, the ghost a Blend leaves, the
adaptive mode's decision mask, 2:3 pulldown, and a cadence break that mis-locks
the inverse telecine until it recovers. It's all the plugin's own output. An FFGL
plugin doesn't have a window to film, so the footage comes from this repo's own
`cdtest --pipe` harness rather than a screen recording, from the same class
Resolume loads. The clips are Resolume's own bundled demo media, played at 2x so
that every frame handed to the plugin is one field.

## Try it in your browser

**<https://cadence-demo.stoatworks-labs.com>**

It isn't the plugin. It's the five shaders from `source/Shaders.cpp`, copied across
unedited and run in WebGL2, with a real ring of recent frames, the plugin's own
field-parity arithmetic ported from `Pulldown.cpp`, and the parameters this
plugin's constructor declares. There's nothing to install, and nothing you load
leaves your machine.

Leave it on Split and Weave and look at the sweeping bar: its edge is serrated,
because the two fields it's woven from were shot a field period apart. Then try
Mode → Bob to watch the block bounce a line, Show Decision under Adaptive to see
the mask that decides, and the *2:3 judder* preset for what a 24 fps film looks
like laid out into 60 fields.

The audio side isn't there, and the page says so: `Break On Onset` needs a
Resolume FFT parameter and a browser hasn't got one.

<!-- downloads:start -->

## Download

**[v0.1.0](https://github.com/stoatworks-labs/cadence/releases/tag/v0.1.0)** — prebuilt for macOS and Windows. Pick your platform:

<details>
<summary><b>macOS</b> — Universal (Apple Silicon + Intel)</summary>

| Build | Download | Size |
| --- | --- | --- |
| Universal (Apple Silicon + Intel) · .dmg disk image | [`cadence-0.1.0-macos-universal.dmg`](https://github.com/stoatworks-labs/cadence/releases/download/v0.1.0/cadence-0.1.0-macos-universal.dmg) | 213 KB |
| Universal (Apple Silicon + Intel) · .zip archive | [`cadence-macos-universal.zip`](https://github.com/stoatworks-labs/cadence/releases/latest/download/cadence-macos-universal.zip) | 177 KB |

</details>

<details>
<summary><b>Windows</b> — x64</summary>

| Build | Download | Size |
| --- | --- | --- |
| x64 · .exe installer | [`cadence-0.1.0-windows-x86_64-setup.exe`](https://github.com/stoatworks-labs/cadence/releases/download/v0.1.0/cadence-0.1.0-windows-x86_64-setup.exe) | 221 KB |
| x64 · .zip archive | [`cadence-windows-x86_64.zip`](https://github.com/stoatworks-labs/cadence/releases/latest/download/cadence-windows-x86_64.zip) | 113 KB |

</details>

All builds, checksums and release notes: [github.com/stoatworks-labs/cadence/releases](https://github.com/stoatworks-labs/cadence/releases).

macOS builds are signed and notarised and open normally. The Windows builds are unsigned, so SmartScreen warns once.

<!-- downloads:end -->

## The one idea

**A field is a slice of time, not just a slice of lines.**

A television picture is two fields 1/50 or 1/60 s apart, each carrying alternate
lines. Cadence treats the clip that way, with one rule (`field k carries the source
frame current at the middle of its own field period`), then puts a film cadence
in front of it and shows the result on a progressive screen through a
deinterlacer you choose.

Everything you recognise falls out of that. None of it is drawn:

| What you see | Why it happens |
| --- | --- |
| **Combing** | A moving object's two fields are `v · T_field` apart, so a weave puts it in two places at once. |
| **Bob bounce** | Line doubling has to invent the missing rows, and the invention lands one row lower on one field than the other — so static fine detail jumps a line each field. |
| **Ghosting** | Averaging two fields of a moving object is two objects at half strength. |
| **Adaptive mistakes** | The per-pixel weave/bob decision, at a threshold too high (combing leaks) or too low (detail goes soft). |
| **3:2 judder** | 24 frames laid into 60 fields cannot be even, so motion moves in a 2-3-2-3 rhythm. |
| **A mis-lock** | An edit landing mid-cycle, which a naive inverse telecine keeps weaving the wrong pair through until it re-locks. |
| **The stutter** | Believing the wrong field came first: two steps forward, one back. |

There's no table of cadences anywhere in the source. 2:3, 2:2 and one-field-per-frame
are the same equation at different rates.

![The adaptive decision mask: white where the two fields disagree and the pixel bobs, black where they agree and it weaves](docs/decision.png)

*`Adaptive` with **Show Decision** on: white is where the two fields disagree
enough that the pixel bobs, black is where they agree and it weaves. Everything
that moved is white; everything that didn't is black. Move **Motion
Threshold** and watch the line between them: too high and combing leaks into the
black, too low and still detail goes soft in the white.*

## Controls

**Source:** how the clip becomes fields.
*Field Source* (`Split`: one input frame per field, alternating parity, which is
the honest one and the default; `Telecine`: the input taken as *Source Rate* and
laid into *Field Rate*; `Cadence Break`: the same with an edit every *Break
Interval*, or on an audio onset), *Source Rate* (24/25/30/60), *Field Rate*
(50/60), *Field Order*, *Swap Field Order*, *Break Interval*, *Break On Onset*,
*Audio*.

**Deinterlace:** *Mode* (`Weave`, `Bob`, `Bob Linear`, `Blend`, `Adaptive`,
`Inverse Telecine`), *Motion Threshold*, *Lock Time*, *Show Decision*.

**Display:** *Display* (`Progressive`, or `Fields` for one field on its own
lines with the rest black, which is what a CRT shows in one field period; where
the clip is transparent, the black lines are transparent too), *Line Filter*.

**Output:** *Mix*.

Three worth knowing:

- **Swap Field Order does nothing under Weave**, and that's correct: a weave
  uses both fields and doesn't care which came first. It shows up the moment a
  mode displays one field at a time.
- **Lock Time** decides whether the inverse telecine re-locks after an edit *at
  all*. Short, and it chases every break; long, and it never converges and sits
  on whatever it locked onto first.
- **Motion Threshold was called Adaptive Threshold until v0.1.1.** FFGL cuts a
  control's name at 16 characters, so Arena, its REST API, Companion and OSC
  only ever saw "Adaptive Thresho". Resolume keeps a control by its name, so a
  composition saved with the old one brings Motion Threshold back at its
  default, 0.15: set it again if you'd moved it.

## Presets in Resolume's own menu

From v0.1.1 Cadence puts six presets in **Resolume's own preset menu** (the
dropdown at the top of the effect's panel):

- **Bob Bounce**: line-doubled fields, so still fine detail bounces a line.
- **Field Blend Ghosting**: the two fields averaged, so anything moving leaves
  a ghost.
- **Swapped Field Order**: the fields shown in the wrong order, the
  two-forward-one-back stutter. It's paired with Bob, because swapping does
  nothing under Weave.
- **2-3 Judder**: Telecine, 24 fps laid into 60 fields.
- **Inverse Telecine Mis-lock**: Cadence Break, an edit about once a second,
  into Inverse Telecine, so it keeps losing its lock and finding it again.
- **CRT Fields**: Display set to Fields, each field on its own lines the way an
  interlaced tube draws it.

The plain combing look, Split into Weave, is the default, so Arena's own reset
gives it. There's nothing to install. The first time Arena or Avenue loads
Cadence, it writes them into
`Documents/Resolume Arena/Presets/Video Effects/SW Cadence/` (Avenue's own
folder in Avenue) before Resolume reads that folder, so they're there on the
first launch. Loaded anywhere else, it writes nothing. The presets leave Field
Order, Break On Onset, the Audio routing, Show Decision, Mix and Arena's own
Opacity alone. Cadence only replaces a preset it wrote and you haven't changed:
edit one and yours stays, delete one and it stays gone. Delete the folder to get
them all back, or set the environment variable `STOATWORKS_ARENA_PRESETS=off` to
stop it writing anything.

## Fixed in v0.1.1

- **The default look never combed in Resolume.** Resolume draws each instant two
  or three times (its preview, its output, its thumbnails) at the same host
  time, and Cadence counted every draw as a new field. Weave then paired two
  copies of the same picture, so Split and Weave never combed; Bob showed one
  field's parity on every frame; Swap Field Order lost its stutter; and the
  telecine ran 1.25 to 1.5 times fast. A repeated draw now shows the fields
  already in hand and advances nothing; more than eight in a row is a stopped
  clock, and every draw counts again.
- **Display: Fields laid opaque black stripes over transparent areas.** The
  black lines now take the clip's own alpha, so a clip with a transparent
  background no longer stripes every layer under it.
- **The host's OpenGL state is handed back as it was found.** Cadence left a ring
  texture bound on unit 1, left the pixel pack alignment at 1, and left the
  clear colour at transparent black whenever it rebuilt its ring.
- **The first instance no longer starts a shell.** It made its log folder with
  `mkdir -p` through the shell, about 7 ms inside Resolume's plugin scan, and a
  quote in the home folder's name broke it. The log now opens at `InitGL`, and
  its folder is made with `mkdir(2)`.
- **Adaptive Threshold is renamed Motion Threshold** (see *Controls*). A saved
  composition's value comes back at the default.

Known and not fixed yet: below 24 fps every frame counts as a jump in time, so
Break On Onset can't fire and the telecine's clock runs slow.

## Status

**v0.1.1, and still early days.** On 2026-09-21 an x64 Windows build of v0.1.0
was registered, loaded and instantiated in **Resolume Arena 7.27.1** (build
15990), and its shaders compiled there. That machine has no GPU: OpenGL came from
**Mesa llvmpipe**, a software rasteriser, dropped in beside Arena. On 2026-11-28
a local v0.1.1 build ran in **Arena 7.29 on macOS** on an Apple M4 Max GPU (its
log has the `GL vendor` and `initialised` lines from Arena), and its six presets
were checked there through the REST API. The contact sheet was shot over a still
test card: CRT Fields draws its field lines, and the motion looks show the card
unchanged, as they should when both fields of every pair are the same picture.
So it has run on a GPU in Resolume, but nobody has watched it comb **moving
video** there. v0.1.1 on Windows: in Arena 7.27.1 in a virtual machine with no graphics card, the CI build loads with all 20 controls as they should be, draws, and lists all six presets, each recalling exactly. Nothing was timed in a host;
the render cost below is the harness on macOS.

Everything else below is the offline harness, which drives the real plugin class
without a window. Measured on an M4 Max, macOS 26.4.1; the table dates from
2026-09-21, and the v0.1.1 rows from 2026-11-28. Run it yourself with
`tools/verify.sh`, which builds the universal bundle from scratch and takes about
fifteen seconds: 31 checks, or 28 without [oxbow](https://github.com/stoatworks-labs/oxbow)
built beside the checkout.

| Check | Result |
| --- | --- |
| Weave combs by exactly `v` | 1,980 rows per speed at v = 1, 3, 7 — **largest error 0 px** |
| Bob bounces one line | a two-line rule's top edge alternates rows 80/81; a one-line rule exists on alternate fields only |
| 2:3 pulldown | runs of `3 2 3 2 …` read back out of the picture; input frames advance 2.47 host frames per source frame against 2.50 wanted. 30→60 and 25→50 give pairs |
| Adaptive collapses | threshold 0 **is** Bob Linear and 1 **is** Weave — **0 of 2,995,200 bytes differ**; 0.15 is neither |
| Swapped field order | shown-field sequence `1 0 3 2 5 4 …` against `0 1 2 3 4 5 …` |
| Inverse telecine | clean 2:3 settles and combs **0** frames once settled; after cadence breaks, **4** re-locks at Lock Time 0.05 s against **0** at 4 s |
| A resize mid-run | ring rebuilt empty, **0** stale pixels, no crash — also across both Field Source changes |
| No dead controls | all **14** swept parameters measurably change the picture |
| Drawn three times a frame (v0.1.1) | `--comb`, `--bob`, `--pattern`, `--swap`, `--lock` and `--ring` all pass with `--repeat 3`, as Resolume draws; **11 of 11** looks are the same picture drawn once and drawn three times |
| The host's GL state (v0.1.1) | `--glstate`: five mode cases, InitGL and 40 draws each, **0** bindings or settings left changed |
| Transparent input (v0.1.1) | `--alpha`: 18 mode, display and filter cases on a clear ground, **0** pixels not transparent; an opaque card under Fields gets opaque black lines |
| Constructor (v0.1.1) | `--construct`: the first in the process **12.2 µs**, the slowest of 50 19.2 µs (it was 7.1 ms) |
| Arena presets (v0.1.1) | the XML compiled into the plugin matches `presets/arena.json` (the preset kit's `build . --check`) |
| macOS binary | a local build is universal (`x86_64 arm64`), exports `plugMain`, plist correct, and ad-hoc signs |
| What a host sees | `oxbow probe`: name `SW Cadence`, id `CD01`, type `effect` |
| Windows x64 DLL (v0.1.0) | 374,272 B, `dumpbin /EXPORTS` shows `plugMain` |
| In Resolume Arena 7.27.1 (Windows, v0.1.0) | listed among 112 video effects under its `idstring` `CD01`; applied from Arena's own effects browser; logged `GL vendor=Mesa renderer=llvmpipe … 4.5 (Core Profile)` then `initialised`, and Arena drew its inspector, groups and all; diag log clean of WARN/ERROR/FAIL |
| Headless on x64 Windows | `oxbow selftest`: **120 frames, gl error 0x0, PASS**, 921,600 of 921,600 pixels lit |
| Host clock unit | seconds under oxbow, **milliseconds** under Arena — the detector met a real host for the first time |
| In Resolume Arena 7.29 (macOS, v0.1.1) | loaded at Arena's start, wrote its six presets into the preset folder (one log line); all six listed under the effect, and adding it with each gives exactly the values `presets/arena.json` asks for. Ran on the GPU over a still card: see above |
| v0.1.1 on Windows | in Arena 7.27.1 in a virtual machine with no graphics card, the CI build loads with all 20 controls as they should be, draws, and lists all six presets, each recalling exactly |
| Render cost (macOS) | **0.52 ms/frame at 1080p**, 2.13 ms at 4K on 2026-11-28 (0.53 and 2.14 on 2026-09-21; 0.86 and 3.18 in Inverse Telecine, which adds a readback per field, measured then) |

**Not done:** never watched combing moving video in Resolume (the Arena run on
macOS was over a still card); no frame timing in any host; no long session and no composition
save/reload in the host (the preset check sets values and reads them back, which
isn't a saved composition coming back); no OpenFX port (not needed for 0.1.x);
the [browser demo](https://cadence-demo.stoatworks-labs.com) runs the plugin's own
shaders but its CPU half is a hand port that nothing but a reader checks, and it
has no audio side at all; no user guide, so the About block has three buttons rather
than four; the audio path has only ever seen a synthetic click train, and no real
audio reached it in Arena either; below 24 fps every frame counts as a jump in
time (see *Fixed in v0.1.1*). `ATTRIBUTIONS.md` is still a provisional hand copy
in the shape the fleet's sync scripts generate; `source/StoatworksAbout.h` is
generated from the project's registration now. See [AGENTS.md](AGENTS.md) for the
full list of what's assumed rather than measured, and for the traps.

## Build

```bash
git clone --recursive https://github.com/stoatworks-labs/cadence
cd cadence
cmake -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build
cmake --install build     # straight into Resolume's Extra Effects folder, on macOS
```

macOS builds universal (arm64 + x86_64) by default; add
`-DCMAKE_OSX_ARCHITECTURES=arm64` for a quicker development build. You'll need
CMake 3.15+, a C++17 compiler and the FFGL SDK submodule (pinned to `b1afaf9`).

A bundle you build yourself is unsigned, which is fine locally: quarantine only
applies to files that arrive from a browser.

The released x64 Windows DLL is built by the release workflow on a GitHub
`windows-latest` runner. The one that ran in Arena was cross-compiled locally in
a Parallels guest on this Mac (ARM64 Windows 11, MSVC 2022 Build Tools,
`cmake -A x64`, vcpkg triplet `x64-windows-static-md`), the same route the
fleet's `winbuild` scripts take, because there's no x64 Windows machine in the
local build loop. The DLL that Arena loaded was 374,272 B and exports `plugMain`.

## Building and testing

The harness renders the real plugin class offline and checks one claim per flag:

```bash
./build/cdtest --out /tmp/frame.png     # the moving test card, through the plugin
./build/cdtest --list                   # every parameter, its kind and default
./build/cdtest --comb                   # a moving bar combs by exactly v
./build/cdtest --bob                    # a two-line detail bounces one line
./build/cdtest --pattern                # 2:3 emits A A B B B C C D D D
./build/cdtest --adaptive               # 0 is Bob Linear, 1 is Weave, pixel-exact
./build/cdtest --swap                   # the two-forward-one-back stutter
./build/cdtest --lock                   # the inverse telecine locks, mis-locks, re-locks
./build/cdtest --ring                   # a resize mid-run clears the ring
./build/cdtest --glstate                # the host's GL state comes back as it was
./build/cdtest --alpha                  # transparent input stays transparent
./build/cdtest --construct              # a constructor takes microseconds
./build/cdtest --comb --repeat 3        # any claim, drawn three times a frame
./build/cdtest --bench                  # 720p through 4K
python3 tools/sweep.py                  # no control is silently dead
python3 demo/tools/check_shaders.py     # the browser demo runs THIS repo's GLSL
tools/verify.sh                         # all of it, from a fresh universal build
```

`--set "Name=value"` sets any control by its display name, repeatably, and
`--tone` pushes a synthetic click train into the audio input. `--repeat N`
draws every frame N times at the same host time, the way Resolume draws its
preview, output and thumbnails, and applies to every check above.

The presets in Resolume's own menu are written by hand in
`presets/arena.json`; the XML compiled into the plugin is built from it by the
fleet's preset kit, and `verify.sh` fails if the two disagree:

```bash
python3 ~/Projects/infrastructure/stoatworks-backend/resolume-presets/arena_presets.py build .
```

Then rebuild, restart Arena (it reads its preset folder once, at startup) and
run the kit's `check .` against it. Without the backend checkout, `verify.sh`
skips that step and says the XML is unchecked.

It also runs as a filter, which is how a clip gets put through the plugin
without a host:

```bash
ffmpeg -i in.mov -f rawvideo -pix_fmt rgba - \
  | ./build/cdtest --pipe --width 1920 --height 1080 --script cues.txt \
  | ffmpeg -f rawvideo -pix_fmt rgba -s 1920x1080 -r 60 -i - out.mov
```

`--script` is a plain text file of `frame  Parameter Name  value` lines, held
before the first key and after the last and interpolated between, so an option
parameter passes through every value on the way, and cues that must cut belong
one frame apart. The clock is driven by the frame index rather than by the rate
the pipe delivers: a field is a slice of time, so a stall upstream mustn't show
up in the finished file as the cadence speeding up.

<!-- attributions:start -->
This project is built on other people's work — see [ATTRIBUTIONS.md](ATTRIBUTIONS.md).
<!-- attributions:end -->

## Licence

MIT — see [LICENSE](LICENSE).

The processes modelled here (2:3 pulldown, weave, bob, field blending,
motion-adaptive deinterlacing and inverse telecine) are decades old and
described in the broadcast engineering literature. No code was taken from any
deinterlacer implementation.
