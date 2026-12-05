#!/bin/zsh
# Progress-aware shader & Metal pipeline preloader for VIctory-macOS.
#
# Usage:
#   tools/macos/preload.sh [--exe <path>] [--host <metal|d3d12>]
#                          [--warm | --full] [--force] [--no-ui] [--jobs <N>]
set -eu

CALLER="$PWD"
SCRIPT_DIR="${0:A:h}"
ROOT="${SCRIPT_DIR:h:h}"
cd "$ROOT"

host="${VICTORY_HOST:-metal}"
exe="${VICTORY_EXE:-${GTA6_EXE:-}}"
warm_pipelines=0
full=0
force=0
no_ui=0
jobs_override=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --exe)
      exe="${2:?--exe requires a path}"
      shift 2
      ;;
    --host)
      host="${2:?--host requires metal or d3d12}"
      shift 2
      ;;
    --warm)
      warm_pipelines=1
      shift
      ;;
    --full)
      warm_pipelines=1
      full=1
      shift
      ;;
    --force)
      force=1
      shift
      ;;
    --no-ui)
      no_ui=1
      shift
      ;;
    --jobs)
      jobs_override="${2:?--jobs requires an integer}"
      shift 2
      ;;
    -h|--help)
      sed -n '2,6p' "$0"
      exit 0
      ;;
    *)
      echo "Unknown preload option: $1" >&2
      exit 1
      ;;
  esac
done

to_posix() {
  local p="$1"
  if [[ "$p" =~ '^[Zz]:' ]]; then
    p="${p:2}"
    p="${p//\\//}"
  fi
  printf '%s' "$p"
}

to_win() {
  local p="$1"
  if [[ "$p" =~ '^[A-Za-z]:' ]]; then
    printf '%s' "$p"
  else
    printf 'Z:%s' "$(printf '%s' "${p:A}" | tr / '\\')"
  fi
}

stat_sig() {
  local p="$1"
  if [[ -f "$p" ]]; then
    /usr/bin/stat -f '%z:%m' "$p" 2>/dev/null || printf 'missing'
  else
    printf 'missing'
  fi
}

# Locate Wine (same order as tools/macos/victory.sh).
WINE_BIN="${WINE:-}"
if [[ -z "$WINE_BIN" ]]; then
  WINE_BIN="$ROOT/target/wine-cx/bin/wine"
  [[ -x "$WINE_BIN" ]] || WINE_BIN="$HOME/Library/Caches/victory-macos/target/wine-cx/bin/wine"
fi
export WINE="$WINE_BIN"
WINESERVER_BIN="$(dirname "$WINE_BIN")/wineserver"

TARGET="x86_64-pc-windows-gnullvm"
export PATH="/opt/homebrew/opt/rustup/bin:$PATH"
target_dir="$ROOT/target"
if command -v cargo >/dev/null 2>&1; then
  cargo_td="$(cargo metadata --format-version 1 --no-deps 2>/dev/null | /usr/bin/plutil -extract target_directory raw -o - - 2>/dev/null || true)"
  [[ -n "$cargo_td" ]] && target_dir="$cargo_td"
fi

WINEPREFIX="${WINEPREFIX:-$ROOT/target/wineprefix-play}"
export WINEPREFIX

# Resolve cache directory inside the prefix.
cache_dir=""
if [[ -n "${VICTORY_CACHE_DIR:-}" && "${VICTORY_CACHE_DIR}" == /* ]]; then
  cache_dir="$VICTORY_CACHE_DIR"
else
  for candidate in "$WINEPREFIX"/drive_c/users/*/AppData/Local/victory/cache(N); do
    if [[ -d "$candidate" ]]; then
      cache_dir="$candidate"
      break
    fi
  done
  if [[ -z "$cache_dir" ]]; then
    cache_dir="$WINEPREFIX/drive_c/users/crossover/AppData/Local/victory/cache"
  fi
fi

# Resolve optional SplashScreenImage from MicrosoftGame.Config beside exe.
splash_path=""
if [[ -n "$exe" ]]; then
  exe_posix="$(to_posix "$exe")"
  if [[ "$exe_posix" != /* ]]; then
    exe_posix="$CALLER/$exe_posix"
  fi
  game_dir="$(dirname "$exe_posix")"
  if [[ -d "$game_dir" ]]; then
    cfg_xml=""
    for candidate in "$game_dir"/MicrosoftGame.[Cc]onfig(N) "$game_dir"/microsoftgame.config(N); do
      if [[ -f "$candidate" ]]; then
        cfg_xml="$candidate"
        break
      fi
    done
    if [[ -n "$cfg_xml" ]]; then
      splash_name="$(sed -nE 's/.*SplashScreenImage="([^"]+)".*/\1/ip' "$cfg_xml" | head -n 1 | tr '\\' '/')"
      if [[ -n "$splash_name" ]]; then
        if [[ -f "$game_dir/$splash_name" ]]; then
          splash_path="$game_dir/$splash_name"
        else
          lower_target="$(printf '%s' "$splash_name" | tr '[:upper:]' '[:lower:]')"
          for f in "$game_dir"/*(N); do
            if [[ "$(printf '%s' "${f:t}" | tr '[:upper:]' '[:lower:]')" == "$lower_target" ]]; then
              splash_path="$f"
              break
            fi
          done
        fi
      fi
    fi
  fi
fi

containers_dir="$cache_dir/shader-containers"
pipelines_dir="$cache_dir/pipelines"
early_file="$pipelines_dir/early-pipelines.txt"
known_file="$pipelines_dir/known-pipelines.bin"
state_file="$cache_dir/preload-state.txt"

containers_count=0
if [[ -d "$containers_dir" ]]; then
  containers_count="$(find "$containers_dir" -type f -name '*.bin' 2>/dev/null | wc -l | tr -d ' ')"
fi

if [[ "$force" -eq 0 && "$containers_count" -eq 0 ]]; then
  if [[ "$warm_pipelines" -eq 0 || ! -f "$known_file" ]]; then
    echo "Shader preload: first run detected — skipping." >&2
    exit 0
  fi
fi

mode="fast"
if [[ "$full" -eq 1 ]]; then
  mode="full"
elif [[ "$warm_pipelines" -eq 1 ]]; then
  mode="used"
fi

release_dir="$target_dir/$TARGET/release"
victory_exe_sig="$(stat_sig "$release_dir/victory.exe")"
if [[ "$host" == "metal" ]]; then
  d3d12_sig="$(stat_sig "$release_dir/victory_d3d12.dll")"
  wine_dll_dir="$(dirname "$WINE_BIN")/../lib/wine/x86_64-windows"
  msc_sig="$(stat_sig "$wine_dll_dir/victorymsc.dll")"
else
  d3d12_sig="d3dmetal"
  msc_sig="d3dmetal"
fi
early_sig="$(stat_sig "$early_file")"
known_sig="$(stat_sig "$known_file")"

current_state=$(
  cat <<EOF
version=1
host=$host
mode=$mode
victory_exe=$victory_exe_sig
d3d12=$d3d12_sig
victorymsc=$msc_sig
containers=$containers_count
early=$early_sig
known=$known_sig
EOF
)

if [[ "$force" -eq 0 && -f "$state_file" ]]; then
  saved_state="$(cat "$state_file" 2>/dev/null || true)"
  if [[ "$saved_state" == "$current_state" ]]; then
    echo "Shader preload: caches up to date — skipping." >&2
    exit 0
  fi
fi

# Determine worker counts.
ncpu="$(/usr/sbin/sysctl -n hw.ncpu 2>/dev/null || echo 8)"
if [[ -n "$jobs_override" ]]; then
  translate_jobs="$jobs_override"
  warm_jobs="$jobs_override"
else
  translate_jobs="$ncpu"
  warm_jobs=$(( ncpu / 2 ))
  (( warm_jobs < 1 )) && warm_jobs=1
  (( warm_jobs > 4 )) && warm_jobs=4
fi

# Compile native AppKit splash UI lazily (no Xcode required; only Command Line Tools swiftc).
ui_bin=""
if [[ "$no_ui" -eq 0 ]] && pgrep -qx WindowServer && command -v swiftc >/dev/null 2>&1; then
  ui_candidate="$target_dir/macos/preload-window"
  ui_src="$ROOT/tools/macos/preload-window.swift"
  if [[ ! -x "$ui_candidate" || "$ui_src" -nt "$ui_candidate" ]]; then
    mkdir -p "${ui_candidate:h}"
    echo "Shader preload: compiling native macOS progress window..." >&2
    if swiftc -O -framework AppKit -framework QuartzCore "$ui_src" -o "$ui_candidate"; then
      ui_bin="$ui_candidate"
    fi
  else
    ui_bin="$ui_candidate"
  fi
fi

containers_win=""
[[ -d "$containers_dir" ]] && containers_win="$(to_win "$containers_dir")"

export VICTORY_HOST="$host"
export VICTORY_PRELOAD_CACHE="$cache_dir"
export VICTORY_PRELOAD_CONTAINERS="$containers_dir"
export VICTORY_PRELOAD_CONTAINERS_WIN="$containers_win"
export VICTORY_PRELOAD_CONTAINERS_COUNT="$containers_count"
export VICTORY_PRELOAD_PIPELINES="$pipelines_dir"
export VICTORY_PRELOAD_MODE="$mode"
export VICTORY_PRELOAD_TRANSLATE_JOBS="$translate_jobs"
export VICTORY_PRELOAD_WARM_JOBS="$warm_jobs"
export VICTORY_PRELOAD_UI_BIN="$ui_bin"
export VICTORY_PRELOAD_SPLASH="$splash_path"
export VICTORY_PRELOAD_WINESERVER="$WINESERVER_BIN"
export VICTORY_PRELOAD_STATE_FILE="$state_file"
export VICTORY_PRELOAD_EXE_PATH="$release_dir/victory.exe"
export VICTORY_PRELOAD_D3D12_PATH="${release_dir}/victory_d3d12.dll"
export VICTORY_PRELOAD_MSC_PATH="${wine_dll_dir:-}/victorymsc.dll"
export VICTORY_PRELOAD_EARLY_PATH="$early_file"
export VICTORY_PRELOAD_KNOWN_PATH="$known_file"
export VICTORY_PRELOAD_ROOT="$ROOT"

exec /usr/bin/python3 -u - <<'PY'
import os
import queue
import re
import signal
import subprocess
import sys
import tempfile
import threading
import time

root = os.environ["VICTORY_PRELOAD_ROOT"]
host = os.environ["VICTORY_HOST"]
cache_dir = os.environ["VICTORY_PRELOAD_CACHE"]
containers_dir = os.environ["VICTORY_PRELOAD_CONTAINERS"]
containers_win = os.environ["VICTORY_PRELOAD_CONTAINERS_WIN"]
containers_count = int(os.environ.get("VICTORY_PRELOAD_CONTAINERS_COUNT", "0"))
pipelines_dir = os.environ["VICTORY_PRELOAD_PIPELINES"]
mode = os.environ["VICTORY_PRELOAD_MODE"]
translate_jobs = os.environ["VICTORY_PRELOAD_TRANSLATE_JOBS"]
warm_jobs = os.environ["VICTORY_PRELOAD_WARM_JOBS"]
ui_bin = os.environ.get("VICTORY_PRELOAD_UI_BIN", "")
splash = os.environ.get("VICTORY_PRELOAD_SPLASH", "")
wineserver_bin = os.environ.get("VICTORY_PRELOAD_WINESERVER", "")
state_file = os.environ["VICTORY_PRELOAD_STATE_FILE"]
exe_path = os.environ.get("VICTORY_PRELOAD_EXE_PATH", "")
d3d12_path = os.environ.get("VICTORY_PRELOAD_D3D12_PATH", "")
msc_path = os.environ.get("VICTORY_PRELOAD_MSC_PATH", "")
early_path = os.environ.get("VICTORY_PRELOAD_EARLY_PATH", "")
known_path = os.environ.get("VICTORY_PRELOAD_KNOWN_PATH", "")

def stat_sig(path: str) -> str:
    try:
        st = os.stat(path)
        return f"{st.st_size}:{int(st.st_mtime)}"
    except OSError:
        return "missing"

def build_state_value() -> str:
    d3d12_sig = stat_sig(d3d12_path) if host == "metal" else "d3dmetal"
    msc_sig = stat_sig(msc_path) if host == "metal" else "d3dmetal"
    lines = [
        "version=1",
        f"host={host}",
        f"mode={mode}",
        f"victory_exe={stat_sig(exe_path)}",
        f"d3d12={d3d12_sig}",
        f"victorymsc={msc_sig}",
        f"containers={containers_count}",
        f"early={stat_sig(early_path)}",
        f"known={stat_sig(known_path)}",
    ]
    return "\n".join(lines) + "\n"

tmp_dir = tempfile.mkdtemp(prefix="victory-preload.")
skip_file = os.path.join(tmp_dir, "skip")

ui_proc = None
if ui_bin and os.path.exists(ui_bin):
    cmd = [
        ui_bin,
        "--title", "GTA VI · Shader & Metal Preload",
        "--subtitle", "Preparing shaders and pipeline caches for your progress...",
        "--skip-file", skip_file,
    ]
    if splash and os.path.exists(splash):
        cmd.extend(["--splash", splash])
    try:
        ui_proc = subprocess.Popen(
            cmd,
            stdin=subprocess.PIPE,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            text=True,
            bufsize=1,
        )
    except Exception:
        ui_proc = None

def ui_send(line: str):
    if ui_proc is not None and ui_proc.stdin is not None and ui_proc.poll() is None:
        try:
            ui_proc.stdin.write(line + "\n")
            ui_proc.stdin.flush()
        except Exception:
            pass

def term_bar(prefix: str, frac: float, right: str, detail: str):
    width = 24
    filled = max(0, min(width, int(round(frac * width))))
    bar = "#" * filled + "-" * (width - filled)
    msg = f"\r{prefix} [{bar}] {right}  {detail}"
    sys.stderr.write(msg[:118].ljust(118))
    sys.stderr.flush()

def fmt_eta(done: int, total: int, elapsed: float) -> str:
    if done <= 0 or total <= done or elapsed < 0.8:
        return ""
    rate = done / elapsed
    if rate <= 0:
        return ""
    rem = int(round((total - done) / rate))
    if rem >= 60:
        return f" · ~{rem // 60}m{rem % 60:02d}s"
    return f" · ~{rem}s"

def skipped() -> bool:
    if os.path.exists(skip_file):
        return True
    if ui_proc is not None and ui_proc.poll() is not None:
        return ui_proc.returncode == 10
    return False

def kill_group(proc: subprocess.Popen):
    if proc.poll() is not None:
        return
    try:
        os.killpg(proc.pid, signal.SIGTERM)
    except Exception:
        pass
    deadline = time.monotonic() + 1.5
    while proc.poll() is None and time.monotonic() < deadline:
        time.sleep(0.05)
    if proc.poll() is None:
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except Exception:
            pass
    if wineserver_bin and os.path.exists(wineserver_bin):
        try:
            subprocess.run([wineserver_bin, "-k"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=3)
            subprocess.run([wineserver_bin, "-w"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=5)
        except Exception:
            pass

def run_monitored(cmd, on_line):
    env = os.environ.copy()
    env["VICTORY_PROGRESS"] = "1"
    proc = subprocess.Popen(
        cmd,
        cwd=root,
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        start_new_session=True,
    )
    q: "queue.Queue[str | None]" = queue.Queue()

    def reader():
        assert proc.stdout is not None
        buf = bytearray()
        try:
            while True:
                chunk = proc.stdout.read(4096)
                if not chunk:
                    break
                for b in chunk:
                    if b in (10, 13):
                        if buf:
                            q.put(buf.decode("utf-8", errors="replace"))
                            buf.clear()
                    else:
                        buf.append(b)
            if buf:
                q.put(buf.decode("utf-8", errors="replace"))
        finally:
            q.put(None)

    t = threading.Thread(target=reader, daemon=True)
    t.start()

    eof = False
    while not eof:
        if skipped():
            kill_group(proc)
            return None
        try:
            item = q.get(timeout=0.08)
        except queue.Empty:
            continue
        if item is None:
            eof = True
        else:
            on_line(item)

    return proc.wait()

try:
    was_skipped = False
    total_steps = 2 if mode == "fast" else 3
    ran_wine = False

    # ── Stage 1: Translate spilled shader containers ───────────────────────────
    ui_send(f"STEP\tSTEP 1/{total_steps}\tTranslating shader containers")
    if containers_count > 0 and containers_win:
        ran_wine = True
        msg = f"Scanning {containers_count:,} spilled shader containers..."
        ui_send(f"INDETERMINATE\tStage 1/{total_steps}\t{msg}")
        if ui_proc is None:
            sys.stderr.write(f"[1/{total_steps}] {msg}\n")
            sys.stderr.flush()

        stage1_re = re.compile(
            r":\s*(\d+)\s+of\s+(\d+)\s+(?:files|containers)\s+\((\d+)%\),\s*([0-9.]+)\s*s"
            r"(?:;\s*all files so far:\s*(\d+)\s+cached,\s*(\d+)\s+translated,\s*(\d+)\s+refused)?"
        )
        summary_re = re.compile(r"^containers\s+(\d+)\s+in\s+([0-9.]+)\s+s:\s+(.*)$")
        t1_start = time.monotonic()

        def handle_s1(line: str):
            m = stage1_re.search(line)
            if m:
                done = int(m.group(1))
                total = max(1, int(m.group(2)))
                pct = int(m.group(3))
                elapsed = max(float(m.group(4)), time.monotonic() - t1_start)
                frac = min(1.0, done / total)
                right = f"{pct}%{fmt_eta(done, total, elapsed)}"
                if m.group(5) is not None:
                    c, tr, rf = int(m.group(5)), int(m.group(6)), int(m.group(7))
                    detail = f"{done:,} / {total:,} files ({c:,} cached, {tr:,} new, {rf:,} refused)"
                else:
                    detail = f"{done:,} / {total:,} containers"
                ui_send(f"PROGRESS\t{frac:.4f}\t{right}\t{detail}")
                if ui_proc is None:
                    term_bar(f"[1/{total_steps}]", frac, right, detail)
                return
            sm = summary_re.match(line.strip())
            if sm:
                detail = f"{int(sm.group(1)):,} shaders checked in {sm.group(2)}s ({sm.group(3)})"
                ui_send(f"PROGRESS\t1.0\t100%\t{detail}")
                if ui_proc is None:
                    sys.stderr.write(f"\n[1/{total_steps}] {detail}\n")
                    sys.stderr.flush()

        rc = run_monitored(
            [
                os.path.join(root, "tools/macos/victory.sh"),
                "translate", "--cache", "--jobs", translate_jobs, containers_win,
            ],
            handle_s1,
        )
        if rc is None or skipped():
            was_skipped = True
    else:
        ui_send("PROGRESS\t1.0\t100%\tNo spilled shader containers to translate yet")

    # ── Stage 2 (opt-in --warm / --full): Pre-compile Metal pipelines ──────────
    if not was_skipped and mode != "fast":
        mode_desc = "all known" if mode == "full" else "your progress"
        ui_send(f"STEP\tSTEP 2/3\tCompiling Metal pipelines ({mode_desc})")
        known_bin = os.path.join(pipelines_dir, "known-pipelines.bin")
        early_txt = os.path.join(pipelines_dir, "early-pipelines.txt")
        early_nonempty = os.path.exists(early_txt) and os.path.getsize(early_txt) > 0

        if os.path.exists(known_bin) and (mode == "full" or early_nonempty):
            ran_wine = True
            ui_send("INDETERMINATE\tStage 2/3\tInspecting known Metal pipelines...")
            if ui_proc is None:
                sys.stderr.write(f"[2/3] Warming Metal pipelines ({mode_desc})...\n")
                sys.stderr.flush()

            head_re = re.compile(r"^(\d+)\s+pipelines known.*?(\d+)\s+to make")
            prog_re = re.compile(r"^(\d+)\s+of\s+(\d+),\s*([0-9.]+)\s*s")
            done_re = re.compile(r"^(\d+)\s+made in\s+([0-9.]+)\s*s")
            t2_start = time.monotonic()
            s2_state = {"known": 0, "todo": 0}

            def handle_s2(line: str):
                s = line.strip()
                hm = head_re.match(s)
                if hm:
                    s2_state["known"] = int(hm.group(1))
                    s2_state["todo"] = int(hm.group(2))
                    if s2_state["todo"] == 0:
                        detail = f"All {s2_state['known']:,} known pipelines already compiled"
                        ui_send(f"PROGRESS\t1.0\t100%\t{detail}")
                        if ui_proc is None:
                            sys.stderr.write(f"[2/3] {detail}\n")
                            sys.stderr.flush()
                    else:
                        detail = f"0 / {s2_state['todo']:,} pipelines to compile ({s2_state['known']:,} known)"
                        ui_send(f"PROGRESS\t0.0\t0%\t{detail}")
                    return
                pm = prog_re.match(s)
                if pm:
                    done = int(pm.group(1))
                    total = max(1, int(pm.group(2)))
                    elapsed = max(float(pm.group(3)), time.monotonic() - t2_start)
                    frac = min(1.0, done / total)
                    pct = int(round(frac * 100))
                    right = f"{pct}%{fmt_eta(done, total, elapsed)}"
                    detail = f"{done:,} / {total:,} Metal pipelines compiled ({mode_desc})"
                    ui_send(f"PROGRESS\t{frac:.4f}\t{right}\t{detail}")
                    if ui_proc is None:
                        term_bar("[2/3]", frac, right, detail)
                    return
                dm = done_re.match(s)
                if dm:
                    detail = f"Compiled {int(dm.group(1)):,} Metal pipelines in {dm.group(2)}s"
                    ui_send(f"PROGRESS\t1.0\t100%\t{detail}")
                    if ui_proc is None:
                        sys.stderr.write(f"\n[2/3] {detail}\n")
                        sys.stderr.flush()

            os.environ.setdefault("VICTORY_WARM_BATCH", "250")
            warm_cmd = [os.path.join(root, "tools/macos/victory.sh"), "warm", "--jobs", warm_jobs]
            if mode != "full":
                warm_cmd.append("--used")
            rc = run_monitored(warm_cmd, handle_s2)
            if rc is None or skipped():
                was_skipped = True
        else:
            detail = "No pipeline book found — enable recording in Settings/Launcher to use deep warm"
            ui_send(f"PROGRESS\t1.0\t100%\t{detail}")
            if ui_proc is None:
                sys.stderr.write(f"[2/3] {detail}\n")
                sys.stderr.flush()

    # ── Final Stage: Warm OS unified page cache for hot startup ────────────────
    if not was_skipped:
        ui_send(f"STEP\tSTEP {total_steps}/{total_steps}\tWarming Metal & pipeline caches in RAM")
        warm_paths = [
            os.path.join(pipelines_dir, "host-pipelines.bin"),
            os.path.join(pipelines_dir, "early-pipelines.txt"),
        ]
        if mode != "fast":
            warm_paths.extend([
                os.path.join(pipelines_dir, "known-pipelines.bin"),
                os.path.join(pipelines_dir, "warm-done.txt"),
            ])
        metal_dir = os.path.join(cache_dir, "metal")
        if os.path.isdir(metal_dir):
            try:
                for entry in os.scandir(metal_dir):
                    if entry.is_file() and entry.name.endswith(".msc"):
                        warm_paths.append(entry.path)
            except Exception:
                pass
        existing = [p for p in warm_paths if os.path.isfile(p)]
        max_bytes = 256 << 20
        deadline = time.monotonic() + 1.5
        read_bytes = 0
        total_hint = max(1, min(max_bytes, sum(os.path.getsize(p) for p in existing[:2000])))
        for p in existing:
            if skipped() or read_bytes >= max_bytes or time.monotonic() >= deadline:
                break
            try:
                with open(p, "rb") as f:
                    while read_bytes < max_bytes:
                        chunk = f.read(1 << 20)
                        if not chunk:
                            break
                        read_bytes += len(chunk)
                frac = min(1.0, read_bytes / total_hint)
                ui_send(f"PROGRESS\t{frac:.4f}\t{int(round(frac * 100))}%\tCached {read_bytes / (1 << 20):.1f} MB in RAM...")
            except Exception:
                pass
        if not was_skipped:
            os.makedirs(cache_dir, exist_ok=True)
            with open(state_file, "w", encoding="utf-8") as sf:
                sf.write(build_state_value())
            ui_send("DONE\tShaders & caches ready — launching GTA VI")
            if ui_proc is None:
                sys.stderr.write(f"[{total_steps}/{total_steps}] Shaders & caches ready ({read_bytes / (1 << 20):.1f} MB warmed).\n")
                sys.stderr.flush()
    else:
        if ui_proc is None:
            sys.stderr.write("\nShader preload skipped — partial cache preserved.\n")
            sys.stderr.flush()

    if ran_wine and wineserver_bin and os.path.exists(wineserver_bin):
        try:
            subprocess.run([wineserver_bin, "-w"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=5)
        except Exception:
            pass

    if ui_proc is not None:
        try:
            ui_proc.wait(timeout=2.5)
        except Exception:
            ui_proc.terminate()
finally:
    if ui_proc is not None and ui_proc.poll() is None:
        ui_proc.terminate()
    try:
        if os.path.exists(skip_file):
            os.remove(skip_file)
        os.rmdir(tmp_dir)
    except Exception:
        pass
PY
