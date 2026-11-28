#!/usr/bin/env bash
#
# Everything that can be checked without a host, in one go.
#
#   tools/verify.sh
#
# It builds the UNIVERSAL Release bundle from scratch and then asks it every
# question this repo knows how to ask. Each check answers one none of the
# others can:
#
#   shaders       does every shader compile, through a real GLSL compiler,
#                 before a host has to find out. A shader that will not
#                 compile presents to an operator as "the effect does
#                 nothing", with the real message buried in a log file.
#   --comb        weave: a bar moving v pixels a frame is offset between the
#                 even and odd lines by exactly v. This is the plugin's
#                 central claim -- a field is a slice of TIME -- and it is
#                 asserted per row, not per picture.
#   --bob         line doubling puts a two-line detail one row lower on one
#                 field than the other, and a one-line detail exists on only
#                 one field at all.
#   --pattern     the telecine really emits A A B B B C C D D D, read back
#                 out of the picture by tagging every input frame with its
#                 own grey level. Also 2:2 at 30->60 and 25->50.
#   --adaptive    Motion Threshold at 0 IS Bob Linear and at 1 IS Weave,
#                 byte for byte, and the middle is neither. A control whose
#                 ends are two other modes is worth proving exactly.
#   --swap        a swapped field order produces the two-forward-one-back
#                 position sequence, asserted as the field index shown.
#   --lock        the inverse telecine settles on a clean cadence and stops
#                 combing; a cadence break combs until it re-locks; and Lock
#                 Time decides whether it re-locks at all. Combing is exact
#                 here rather than judged: two fields of one film frame carry
#                 the same input frame, so a woven pair with two different
#                 source serials IS combed.
#   --ring        a resize mid-run, and a Field Source change that resizes
#                 the ring, rebuild it empty without a crash and without a
#                 pixel of the old picture surviving.
#   --glstate     every draw hands the host's GL context back as it found
#                 it: every binding on every unit 0, unit 0 active, and the
#                 viewport, clear colour and pixel-store alignment untouched.
#                 A leak here is the HOST's bug report, never this plugin's.
#   --alpha       where the input is transparent the output is (0,0,0,0) in
#                 every mode, and an opaque clip's Fields lines are still
#                 opaque black. Resolume hands an effect premultiplied alpha.
#   --construct   the constructor, the first in the process included, takes
#                 microseconds. Arena 7.29 deletes the SDK's prototype on
#                 another thread while a slow one is still running.
#   repeat        Resolume draws every instant two or three times -- preview,
#                 output, a thumbnail -- at the same host time. The claims
#                 above run again with every frame drawn three times, and a
#                 run of each look drawn once and drawn three times must be
#                 the same picture byte for byte.
#   demo          that demo/plugin.js still carries the plugin's OWN five
#                 shaders, character for character. The browser demo's whole
#                 claim is that what it runs is this repository's GLSL, and two
#                 copies of a shader is exactly the arrangement that drifts --
#                 invisibly from both sides, because the plugin keeps working
#                 and the page keeps working.
#   sweep.py      that no control is silently dead. A GLSL uniform whose name
#                 does not match the C++ is ignored without a word, so this is
#                 the only thing standing between a typo and a shipped slider
#                 that does nothing.
#   registration  that the bundle contains a plugin at all -- a file-scope
#                 CFFGLPluginInfo nothing names, which a linker may drop while
#                 still producing a bundle that loads and exports plugMain.
#   lipo          is the macOS build really universal, or did CMake latch the
#                 architecture list before the setting arrived and report
#                 success anyway.
#   plist         does CFBundleExecutable name the binary that is actually on
#                 disk -- if it does not, codesign reports "code object is not
#                 signed at all" about a NESTED object and mentions neither
#                 the plist nor the cause.
#   codesign      the exact command the release job runs, against a copy, so a
#                 verify run never leaves a signature on the build tree.
#   oxbow         the name, the id and the type a HOST sees, which nothing
#                 else here reaches.
#
#   --bench       the render cost. Not pass/fail -- there is no threshold
#                 worth asserting on somebody else's GPU -- but a verify run
#                 leaves a timing on the record, which is what turns "it feels
#                 slower" into a comparison.
#
# The last four are release-job work done locally on purpose. A check that
# only runs in CI, after a tag, is a check that will catch you after the tag.
set -uo pipefail

cd "$(dirname "$0")/.."

# oxbow, the FFGL test host. It sits beside this repo's checkout -- and from
# a git worktree `..` is the worktrees folder, not Projects/resolume, so the
# main checkout is found through git's common dir as well. OXBOW names the
# binary outright.
OXBOW_REPO=""
for candidate in "../oxbow" \
                 "$(dirname "$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)")/../oxbow"; do
	if [ -d "$candidate/build" ]; then
		OXBOW_REPO="$candidate"
		break
	fi
done
OXBOW_REPO="${OXBOW_REPO:-../oxbow}"

# The universal build IS the thing being verified, so it is built here rather
# than assumed. build/ stays whatever the developer left it.
BUILD="${BUILD:-build-universal}"

failures=()

step() { printf '\n\033[1m== %s\033[0m\n' "$1"; }
fail() { printf '   \033[31mFAIL\033[0m %s\n' "$1"; failures+=("$1"); }
pass() { printf '   \033[32mok\033[0m   %s\n' "$1"; }

#---------------------------------------------------------------------------
# Every shader, through a real GLSL compiler, before a host has to find out.
#
# --target-env=opengl4.5 with -fauto-map-locations: glslc targets SPIR-V,
# which demands an explicit layout( location ) on every uniform and varying.
# Those are Vulkan rules and not GLSL ones, and without the flag every shader
# "fails" for reasons that have nothing to do with the code.
#
# glslc is optional -- `brew install shaderc` -- so a machine without it skips
# rather than fails.
#---------------------------------------------------------------------------
shaders_compile() {
	local dir bad=0 n=0 shader

	if ! command -v glslc >/dev/null 2>&1; then
		printf '   skipped: glslc not installed (brew install shaderc)\n'
		return 0
	fi

	dir="$( mktemp -d )"

	python3 - "$dir" <<'SHADERS_PY'
import re, sys, pathlib
out = pathlib.Path( sys.argv[ 1 ] )

# Where this repo keeps its GLSL.
FILES = [
	"source/Shaders.cpp",
]

# A shader may be several ADJACENT raw strings -- MSVC caps one literal at
# about 16 KB -- so everything up to the terminating semicolon is joined.
# Nothing here is split today; the joining is what stops a future split from
# silently dropping half a shader out of this check.
named = {}
for f in FILES:
	text = pathlib.Path( f ).read_text()
	for m in re.finditer( r'(\w+)\s*=\s*((?:\s*(?://[^\n]*\n)*\s*R"\(.*?\)")+)\s*;', text, re.S ):
		named[ m.group( 1 ) ] = "".join( re.findall( r'R"\((.*?)\)"', m.group( 2 ), re.S ) )

def emit( name, body ):
	# The vertex shader is the one that writes gl_Position; everything else is
	# a fragment shader. glslc takes the stage from the extension.
	ext = ".vert" if re.search( r"\bgl_Position\s*=", body ) else ".frag"
	( out / ( name + ext ) ).write_text( body )

for name, body in named.items():
	if body.lstrip().startswith( "#version" ) and "void main" in body:
		emit( name, body )
SHADERS_PY

	for shader in "$dir"/*.vert "$dir"/*.frag; do
		[ -e "$shader" ] || continue
		n=$(( n + 1 ))
		if ! glslc --target-env=opengl4.5 -fauto-map-locations \
			   "$shader" -o /dev/null 2>"$dir/err"; then
			printf '   %s does not compile\n' "$( basename "$shader" )"
			sed "s|$dir/||; s|^|      |" "$dir/err"
			bad=$(( bad + 1 ))
		fi
	done

	if [ "$n" -eq 0 ]; then
		# No shaders at all is a FAILURE, not a pass. It means the extraction
		# has lost track of where this repo keeps its GLSL, and a check that
		# silently looks at nothing is worse than no check.
		printf '   no shaders were extracted -- the extraction has gone stale\n'
		rm -rf "$dir"
		return 1
	fi

	if [ "$bad" -eq 0 ]; then
		printf '   %d shaders, all compile\n' "$n"
	fi
	rm -rf "$dir"
	return "$bad"
}

step "shaders: every one through a real GLSL compiler"
if shaders_compile; then
	pass "every shader compiles"
else
	fail "a shader does not compile"
fi

#---------------------------------------------------------------------------
# The build being verified. Universal, Release, from a clean configure.
#---------------------------------------------------------------------------
step "build: a fresh universal Release build"
rm -rf "$BUILD"
if cmake -B "$BUILD" -DCMAKE_BUILD_TYPE=Release >/dev/null 2>&1 \
	&& cmake --build "$BUILD" --parallel >/dev/null 2>&1; then
	pass "configures and builds"
else
	fail "the universal build failed -- run: cmake -B $BUILD -DCMAKE_BUILD_TYPE=Release && cmake --build $BUILD"
	printf '\nFAILURES:\n'
	printf '  %s\n' "${failures[@]}"
	exit 1
fi

TEST="$BUILD/cdtest"

#---------------------------------------------------------------------------
# The claims.
#---------------------------------------------------------------------------
for check in comb bob pattern adaptive swap lock ring glstate alpha construct; do
	step "$check"
	if "$TEST" --"$check"; then
		pass "cdtest --$check"
	else
		fail "cdtest --$check"
	fi
done

#---------------------------------------------------------------------------
# Repeat draws. Resolume draws one instant for its preview, its output and a
# thumbnail, with SetTime handing over the same time each draw, and a plugin
# that advances per DRAW rather than per elapsed time passes every
# single-draw check above while being wrong in the host. Here it was every
# claim at once: a field per draw, so Weave on Split paired two copies of one
# picture and never combed, and the telecine's clock ran 1.25 to 1.5 times
# fast.
#---------------------------------------------------------------------------
step "repeat: every claim with each frame drawn three times"
for check in comb bob pattern swap lock ring; do
	if "$TEST" --"$check" --repeat 3 >/dev/null 2>&1; then
		pass "cdtest --$check --repeat 3"
	else
		fail "cdtest --$check --repeat 3 -- a repeat draw advanced the field stream"
	fi
done

step "repeat: each look drawn once and three times is the same picture"
repeat_dir=$( mktemp -d )
repeat_looks=0
repeat_same=0
repeat_look() {
	local name="$1"
	shift
	repeat_looks=$(( repeat_looks + 1 ))
	if "$TEST" --size 320x180 --frames 90 "$@" --out "$repeat_dir/$name-1.png" >/dev/null 2>&1 \
		&& "$TEST" --size 320x180 --frames 90 --repeat 3 "$@" --out "$repeat_dir/$name-3.png" >/dev/null 2>&1 \
		&& cmp -s "$repeat_dir/$name-1.png" "$repeat_dir/$name-3.png"; then
		repeat_same=$(( repeat_same + 1 ))
	else
		printf '   %s differs drawn three times\n' "$name"
	fi
}
repeat_look weave
repeat_look bob --set "Mode=1"
repeat_look bob-swapped --set "Mode=1" --set "Swap Field Order=1"
repeat_look telecine-bob-linear --set "Field Source=1" --set "Mode=2"
repeat_look telecine-blend --set "Field Source=1" --set "Mode=3"
repeat_look telecine-decision --set "Field Source=1" --set "Mode=4" --set "Show Decision=1"
repeat_look break-itc-onset --set "Field Source=2" --set "Mode=5" --set "Break On Onset=1" --set "Break Interval=1" --tone
repeat_look break-itc-interval --set "Field Source=2" --set "Mode=5" --set "Break Interval=0.2"
repeat_look telecine-fields --set "Field Source=1" --set "Display=1"
repeat_look split-filter-mix --set "Line Filter=0.5" --set "Mix=0.6"
repeat_look pal-bottom-adaptive --set "Field Source=1" --set "Source Rate=1" --set "Field Rate=0" --set "Field Order=1" --set "Mode=4"
rm -rf "$repeat_dir"
printf '   %d of %d looks identical drawn once and drawn three times\n' "$repeat_same" "$repeat_looks"
if (( repeat_same == repeat_looks )); then
	pass "a repeat draw shows the frame already in hand and advances nothing"
else
	fail "repeat: a look changes when each frame is drawn three times"
fi

step "sweep: no control silently dead"
if python3 tools/sweep.py --binary "$TEST" > /tmp/cadence-sweep.txt 2>&1; then
	tail -1 /tmp/cadence-sweep.txt
	pass "every control reaches the picture"
else
	printf '   *** dead controls, see /tmp/cadence-sweep.txt\n'
	tail -6 /tmp/cadence-sweep.txt
	fail "tools/sweep.py reports a dead control"
fi

step "demo: the browser page runs the plugin's own shaders"
if [ -f demo/tools/check_shaders.py ]; then
	if python3 demo/tools/check_shaders.py > /tmp/cadence-demo.txt 2>&1; then
		tail -1 /tmp/cadence-demo.txt
		pass "demo/plugin.js carries the plugin's GLSL, character for character"
	else
		printf '   *** the demo has drifted, see /tmp/cadence-demo.txt\n'
		tail -12 /tmp/cadence-demo.txt
		fail "demo/plugin.js no longer matches source/Shaders.cpp"
	fi
else
	printf '   skipped: demo/tools/check_shaders.py is not here\n'
fi

step "bench: the render cost, for the record"
"$TEST" --bench --frames 60 2>&1 | sed -n '3,8p'

#---------------------------------------------------------------------------
# The bundle, as a host meets it.
#---------------------------------------------------------------------------
BUNDLE="$BUILD/Cadence.bundle"
BIN="$BUNDLE/Contents/MacOS/Cadence"

if [ "$(uname)" = "Darwin" ] && [ -d "$BUNDLE" ]; then
	step "registration"
	# Captured, then matched -- never `nm ... | grep -q`. Under `set -o
	# pipefail` a `grep -q` that FINDS its match exits immediately, the writer
	# upstream takes SIGPIPE, and the PIPELINE reports failure even though the
	# symbol is there. It is output-size dependent, so it fires on the bigger
	# binary first and looks intermittent.
	symbols=$( nm -gU "$BIN" 2>/dev/null )
	case "$symbols" in
		*_plugMain*) pass "exports plugMain" ;;
		*) fail "no plugMain -- the host will load the bundle and find no plugins" ;;
	esac

	step "lipo: universal"
	archs=$( lipo -archs "$BIN" 2>/dev/null )
	printf '   architectures: %s\n' "$archs"
	case "$archs" in *arm64*) pass "arm64 present" ;; *) fail "no arm64 (got: $archs)" ;; esac
	case "$archs" in *x86_64*) pass "x86_64 present" ;; *) fail "no x86_64 (got: $archs) -- a universal build was asked for" ;; esac

	step "plist"
	exe=$( /usr/libexec/PlistBuddy -c "Print :CFBundleExecutable" "$BUNDLE/Contents/Info.plist" 2>/dev/null )
	if [ -n "$exe" ] && [ -f "$BUNDLE/Contents/MacOS/$exe" ]; then
		pass "CFBundleExecutable ($exe) is on disk"
	else
		fail "CFBundleExecutable is '$exe' but no such binary exists -- codesign will fail after the tag"
	fi
	ident=$( /usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$BUNDLE/Contents/Info.plist" 2>/dev/null )
	if [ "$ident" = "com.stoatworks.ffgl.cadence" ]; then
		pass "CFBundleIdentifier is $ident"
	else
		fail "CFBundleIdentifier is '$ident', expected com.stoatworks.ffgl.cadence"
	fi

	step "codesign"
	# On a COPY, so a verify run never leaves a signature on the build tree
	# that the release job did not put there.
	tmp=$( mktemp -d )
	cp -R "$BUNDLE" "$tmp/" 2>/dev/null
	if codesign --force --sign - --timestamp=none "$tmp/Cadence.bundle" >/dev/null 2>&1; then
		pass "ad-hoc signs (the command the release job runs)"
	else
		fail "ad-hoc signing failed"
		codesign --force --sign - --timestamp=none "$tmp/Cadence.bundle" 2>&1 | sed 's/^/       /'
	fi
	rm -rf "$tmp"

	step "oxbow: the name, id and type a host sees"
	OXBOW="${OXBOW:-$OXBOW_REPO/build/oxbow}"
	if [ -x "$OXBOW" ]; then
		out=$( "$OXBOW" probe "$BUNDLE" 2>&1 )
		printf '%s\n' "$out" | sed -n '1,8p' | sed 's/^/   /'
		case "$out" in *"SW Cadence"*) pass "name is SW Cadence" ;; *) fail "the host does not see the name SW Cadence" ;; esac
		case "$out" in *CD01*) pass "id is CD01" ;; *) fail "the host does not see the id CD01" ;; esac
		case "$out" in *"type:        effect"*) pass "type is effect" ;; *) fail "the host does not see an effect" ;; esac
	else
		printf '   skipped: oxbow not built at %s\n' "$OXBOW"
	fi
fi

# ---------------------------------------------------------------------------
# Resolume's own preset menu.
#
# presets/arena.json is written by hand (there is no Preset control), and
# the XML CMake compiles in is built from it by
# stoatworks-backend/resolume-presets. It must be current. The kit lives outside this repo, so a machine
# without the backend checkout skips that half.
# ---------------------------------------------------------------------------
step "Arena presets"
KIT="${ARENA_PRESETS_KIT:-$HOME/Projects/infrastructure/stoatworks-backend/resolume-presets/arena_presets.py}"
if [[ ! -f "$KIT" ]]; then
	printf '   skipped: no kit at %s -- presets/arena/**.xml is UNCHECKED\n' "$KIT"
elif python3 "$KIT" build . --check >/dev/null 2>&1; then
	pass "presets/arena/**.xml agrees with presets/arena.json"
else
	fail "presets/arena/**.xml is stale: run $KIT build ."
fi

printf '\n'
if (( ${#failures[@]} == 0 )); then
	printf '\033[32mall checks passed\033[0m\n'
	exit 0
fi

printf '\033[31mFAILURES:\033[0m\n'
printf '  %s\n' "${failures[@]}"
exit 1
