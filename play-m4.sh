#!/bin/zsh
# Optimized Metal (default) / D3DMetal (--d3dmetal) launcher for Apple Silicon
# 16 GB Macs (Series S ONLY) with automatic progress-aware shader preload.
# Usage:
#   ./play-m4.sh [--metal | --d3dmetal] [--turbo] [--native-detail] [--metalfx | --no-metalfx] [--framegen] [--hud]
#                [--unlock-fps | --fps <30|60|120|unlimited>]
#                [--exe <path>] [--no-preload | --preload-only | --preload-warm | --preload-full]
#                [--preload-force | --no-ui] [--record-pipelines] [extra victory args]
set -eu

CALLER="$PWD"
ROOT="${0:A:h}"
cd "$ROOT"

host="${VICTORY_HOST:-metal}"
exe="${VICTORY_EXE:-${GTA6_EXE:-}}"
exe_from_cli=0
print_exe=0
turbo=0
native_detail=0
preload="${VICTORY_PRELOAD:-1}"
preload_only=0
preload_args=()
extra_args=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --series-s)
      shift
      ;;
    --metal)
      host="metal"
      shift
      ;;
    --d3dmetal)
      host="d3d12"
      shift
      ;;
    --turbo)
      turbo=1
      shift
      ;;
    --native-detail)
      native_detail=1
      shift
      ;;
    --metalfx)
      export VICTORY_METALFX=1
      shift
      ;;
    --no-metalfx)
      export VICTORY_METALFX=0
      export VICTORY_UPSCALER="${VICTORY_UPSCALER:-6}"
      shift
      ;;
    --framegen)
      export VICTORY_FRAMEGEN=1
      shift
      ;;
    --no-framegen)
      export VICTORY_FRAMEGEN=0
      shift
      ;;
    --hud)
      export VICTORY_HUD=1
      shift
      ;;
    --unlock-fps)
      export VICTORY_FRAME_HZ=unlimited
      shift
      ;;
    --fps)
      export VICTORY_FRAME_HZ="${2:?--fps requires a rate (e.g. 30, 60, 120, unlimited)}"
      shift 2
      ;;
    --preload)
      preload=1
      shift
      ;;
    --no-preload)
      preload=0
      shift
      ;;
    --preload-only)
      preload=1
      preload_only=1
      shift
      ;;
    --preload-warm)
      preload=1
      preload_args+=(--warm)
      shift
      ;;
    --preload-full)
      preload=1
      preload_args+=(--full)
      shift
      ;;
    --preload-force)
      preload=1
      preload_args+=(--force)
      shift
      ;;
    --record-pipelines)
      export VICTORY_PIPELINE_BOOK=1
      shift
      ;;
    --no-ui)
      preload_args+=(--no-ui)
      shift
      ;;
    --exe)
      exe="${2:?--exe requires a path to game_scarlett_master.exe}"
      exe_from_cli=1
      shift 2
      ;;
    --print-exe)
      print_exe=1
      shift
      ;;
    *)
      extra_args+=("$1")
      shift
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

find_exe_in_dir() {
  local dir
  dir="$(to_posix "$1")"
  [[ -d "$dir" ]] || return 1
  for name in game_scarlett_master.exe GameScarlettMaster.exe; do
    if [[ -f "$dir/$name" ]]; then
      exe="${dir:A}/$name"
      return 0
    fi
  done
  return 1
}

if [[ -z "$exe" ]]; then
  for dir in "$ROOT" "$ROOT/Game" "$ROOT/.." "$ROOT/../Game" "$CALLER" "$CALLER/Game"; do
    find_exe_in_dir "$dir" && break || true
  done
fi

if [[ -z "$exe" && -n "${VICTORY_GAME_DIR:-}" ]]; then
  find_exe_in_dir "$VICTORY_GAME_DIR" || true
fi

cfg="${VICTORY_CONFIG:-$ROOT/victory.toml}"
if [[ -z "$exe" && -f "$cfg" ]]; then
  cfg_dir="$(awk -F= '/^[[:space:]]*game_dir[[:space:]]*=/{print $2; exit}' "$cfg" | sed -E "s/^[[:space:]]*['\"]?//; s/['\"]?[[:space:]]*(#.*)?$//")"
  if [[ -n "$cfg_dir" ]]; then
    find_exe_in_dir "$cfg_dir" || true
  fi
fi

last_exe_file="$ROOT/target/.last-exe"
if [[ -z "$exe" && -f "$last_exe_file" ]]; then
  cached_exe="$(cat "$last_exe_file")"
  if [[ -n "$cached_exe" && -f "$(to_posix "$cached_exe")" ]]; then
    exe="$cached_exe"
  fi
fi

if [[ -z "$exe" ]]; then
  echo "Could not find game_scarlett_master.exe (or GameScarlettMaster.exe)." >&2
  echo "Unpack this folder into your game directory, set game_dir in victory.toml," >&2
  echo "or pass once: $0 [--metal | --d3dmetal] --exe /path/to/game_scarlett_master.exe" >&2
  exit 2
fi

if [[ ! "$exe" =~ '^[A-Za-z]:' ]]; then
  if [[ "$exe" != /* ]]; then
    exe="$CALLER/$exe"
  fi
  exe="${exe:A}"
  exe="Z:$(printf '%s' "$exe" | tr / '\\')"
fi

if [[ "$exe_from_cli" -eq 1 && -f "$(to_posix "$exe")" ]]; then
  mkdir -p "$ROOT/target"
  printf '%s\n' "$exe" > "$last_exe_file"
fi

if [[ "$print_exe" -eq 1 ]]; then
  printf '%s\n' "$exe"
  exit 0
fi

export VICTORY_HOST="$host"
export VICTORY_SET="${VICTORY_SET:-m5air-16gb}"
export VICTORY_GPU_BUDGET_MB="${VICTORY_GPU_BUDGET_MB:-8704}"
export VICTORY_EVICT_EVERY="${VICTORY_EVICT_EVERY:-30}"
export VICTORY_RAM_LOW="${VICTORY_RAM_LOW:-0.10}"
export VICTORY_RAM_FREE="${VICTORY_RAM_FREE:-0.15}"
export VICTORY_IDLE_RELEASE_S="${VICTORY_IDLE_RELEASE_S:-45}"
export VICTORY_SYNC_EARLY="${VICTORY_SYNC_EARLY:-1}"
export VICTORY_UPLOAD_EARLY="${VICTORY_UPLOAD_EARLY:-1}"
export VICTORY_ASYNC_PRESENT="${VICTORY_ASYNC_PRESENT:-1}"
export VICTORY_HEAP_WALK_CACHE="${VICTORY_HEAP_WALK_CACHE:-1}"
export VICTORY_PLACED_AT_ONCE="${VICTORY_PLACED_AT_ONCE:-keep}"
export VICTORY_SLOT_STRIPES="${VICTORY_SLOT_STRIPES:-1}"
export VICTORY_SLOT_GROUP="${VICTORY_SLOT_GROUP:-1}"
export VICTORY_LIST_FAST="${VICTORY_LIST_FAST:-1}"
export VICTORY_TABLE_MEMO="${VICTORY_TABLE_MEMO:-1}"
export VICTORY_STALE_LEFT="${VICTORY_STALE_LEFT:-0}"
export VICTORY_PARALLEL_COPIES="${VICTORY_PARALLEL_COPIES:-1}"
export VICTORY_EVICT_INDEX="${VICTORY_EVICT_INDEX:-1}"
export VICTORY_SLOT_ONCE="${VICTORY_SLOT_ONCE:-0}"
export VICTORY_TWIN_CLEAR_SKIP="${VICTORY_TWIN_CLEAR_SKIP:-1}"
export VICTORY_TWIN_UAV_READS="${VICTORY_TWIN_UAV_READS:-1}"
export VICTORY_BVH_BOUNDS="${VICTORY_BVH_BOUNDS:-1}"
export VICTORY_ATOMIC_RACY="${VICTORY_ATOMIC_RACY:-1}"
export VICTORY_SKIP_BINK="${VICTORY_SKIP_BINK:-1}"
export VICTORY_HEAP_WORKER="${VICTORY_HEAP_WORKER:-1}"
export VICTORY_CORES="${VICTORY_CORES:-auto}"
export VICTORY_PIPELINE_POOL="${VICTORY_PIPELINE_POOL:-auto}"
export VICTORY_PIPELINE_AHEAD="${VICTORY_PIPELINE_AHEAD:-1}"
export VICTORY_WRITTEN_CACHE="${VICTORY_WRITTEN_CACHE:-1}"
export VICTORY_GPU_HEAPS="${VICTORY_GPU_HEAPS:-1}"
export VICTORY_FLIGHT1="${VICTORY_FLIGHT1:-1}"
export VICTORY_TEXTURE_BACK="${VICTORY_TEXTURE_BACK:-1}"
export VICTORY_LEAVE_OUT="${VICTORY_LEAVE_OUT:-MirrorReflection,InterpolateStrands,HairStrand,VisHair,TiledHairBlur,PuddleDetect,CascadeShadows_Ped,CableShadow}"
export VICTORY_PATCH_AMD="${VICTORY_PATCH_AMD:-1}"
export VICTORY_MWAITX_WAKE="${VICTORY_MWAITX_WAKE:-1}"
export VICTORY_APU_THREAD="${VICTORY_APU_THREAD:-1}"
export VICTORY_HOST_QOS="${VICTORY_HOST_QOS:-1}"
export VICTORY_PIPELINE_BOOK="${VICTORY_PIPELINE_BOOK:-0}"

if [[ "$VICTORY_HOST" == "metal" ]]; then
  export VICTORY_METALFX="${VICTORY_METALFX:-0}"
  export VICTORY_FRAMEGEN="${VICTORY_FRAMEGEN:-0}"
  if [[ "${VICTORY_FRAMEGEN:-0}" == "1" ]]; then
    export VICTORY_METALFX=1
    export VICTORY_UPSCALER="${VICTORY_UPSCALER:-7}"
    export VICTORY_RENDER_SCALE="${VICTORY_RENDER_SCALE:-0.70}"
  elif [[ "${VICTORY_METALFX:-0}" == "1" ]]; then
    export VICTORY_UPSCALER="${VICTORY_UPSCALER:-7}"
    export VICTORY_RENDER_SCALE="${VICTORY_RENDER_SCALE:-0.70}"
  else
    export VICTORY_UPSCALER="${VICTORY_UPSCALER:-6}"
    export VICTORY_RENDER_SCALE="${VICTORY_RENDER_SCALE:-1.0}"
  fi
  export VICTORY_D3D12_ENCODER_ORDER="${VICTORY_D3D12_ENCODER_ORDER:-d3d12}"
  export VICTORY_D3D12_ASYNC_PRESENT="${VICTORY_D3D12_ASYNC_PRESENT:-1}"
  export VICTORY_UAV_SIZE_LEVEL0="${VICTORY_UAV_SIZE_LEVEL0:-07f451a14b13fecb}"
  export VICTORY_D3D12_COPY_ENCODERS="${VICTORY_D3D12_COPY_ENCODERS:-merge}"
  export VICTORY_D3D12_COMMIT_EVERY="${VICTORY_D3D12_COMMIT_EVERY:-512}"
  export VICTORY_D3D12_COMMIT_FIRST="${VICTORY_D3D12_COMMIT_FIRST:-64}"
  export VICTORY_D3D12_BUFFER_POOL="${VICTORY_D3D12_BUFFER_POOL:-1}"
  export VICTORY_D3D12_BUFFER_POOL_MB="${VICTORY_D3D12_BUFFER_POOL_MB:-128}"
  export VICTORY_D3D12_GPU_KEEP="${VICTORY_D3D12_GPU_KEEP:-250}"
  export VICTORY_D3D12_WRITABLE_ALIAS="${VICTORY_D3D12_WRITABLE_ALIAS:-1}"
  export VICTORY_ALIAS_BUFFERS="${VICTORY_ALIAS_BUFFERS:-1}"
  export VICTORY_INPLACE_BUFFERS="${VICTORY_INPLACE_BUFFERS:-1}"
  export VICTORY_INPLACE_MARKED_WIDENED="${VICTORY_INPLACE_MARKED_WIDENED:-1}"
  export VICTORY_ASYNC_COMPUTE="${VICTORY_ASYNC_COMPUTE:-0}"

  if [[ -z "${VICTORY_D3D12_PIPELINE_ARCHIVE:-}" ]]; then
    prefix_dir="${WINEPREFIX:-$ROOT/target/wineprefix-play}"
    archive_dir=""
    for cand in "$prefix_dir"/drive_c/users/*/AppData/Local/victory/cache(N); do
      if [[ -d "$cand" ]]; then
        archive_dir="$cand/metal-archive"
        break
      fi
    done
    [[ -z "$archive_dir" ]] && archive_dir="$prefix_dir/drive_c/users/crossover/AppData/Local/victory/cache/metal-archive"
    export VICTORY_D3D12_PIPELINE_ARCHIVE="$archive_dir"
  fi
  export VICTORY_D3D12_PIPELINE_ARCHIVE_MB="${VICTORY_D3D12_PIPELINE_ARCHIVE_MB:-1024}"

  if [[ "${VICTORY_FRAMEGEN:-0}" == "1" ]]; then
    fx_dir="$ROOT/target/victoryfx"
    if [[ ! -f "$fx_dir/x86_64-windows/victoryfx.dll" && -x "$ROOT/tools/macos/build-victoryfx.sh" ]]; then
      "$ROOT/tools/macos/build-victoryfx.sh" "$fx_dir" >&2 || true
    fi
    if [[ -f "$fx_dir/x86_64-windows/victoryfx.dll" ]]; then
      export WINEDLLPATH="${fx_dir}${WINEDLLPATH:+:$WINEDLLPATH}"
    fi
  fi
else
  export VICTORY_UPSCALER="${VICTORY_UPSCALER:-6}"
fi

if [[ "$turbo" -eq 1 ]]; then
  export VICTORY_RENDER_SCALE="${VICTORY_RENDER_SCALE:-0.5}"
  export VICTORY_METALFX="${VICTORY_METALFX:-1}"
  export VICTORY_SKIP_WEAPON_SLOD="${VICTORY_SKIP_WEAPON_SLOD:-1}"
  export VICTORY_SKIP_RIVER_SLOD="${VICTORY_SKIP_RIVER_SLOD:-1}"
  export VICTORY_AMBIENT_SHADE="${VICTORY_AMBIENT_SHADE:-0}"
fi

if [[ "$native_detail" -eq 0 ]]; then
  if [[ "$turbo" -eq 1 ]]; then
    export VICTORY_LOD_SCALE="${VICTORY_LOD_SCALE:-0.35}"
    export VICTORY_SMALL_CULL="${VICTORY_SMALL_CULL:-2.5}"
    export VICTORY_VEHICLE_LOD_BIAS="${VICTORY_VEHICLE_LOD_BIAS:-0.5}"
    export VICTORY_LOW_SHADOWS="${VICTORY_LOW_SHADOWS:-768}"
    export VICTORY_SHADOW_DIST="${VICTORY_SHADOW_DIST:-min}"
    export VICTORY_LOW_VOLUMETRIC="${VICTORY_LOW_VOLUMETRIC:-1}"
    export VICTORY_VOLUMETRIC_QUALITY="${VICTORY_VOLUMETRIC_QUALITY:-1}"
    export VICTORY_TREE_QUALITY="${VICTORY_TREE_QUALITY:-1}"
    export VICTORY_FOLIAGE_TIER="${VICTORY_FOLIAGE_TIER:-0}"
    export VICTORY_TESS_LOW="${VICTORY_TESS_LOW:-1}"
    export VICTORY_ITER_TIER="${VICTORY_ITER_TIER:-0}"
    export VICTORY_WORLD_DIST_SCALE="${VICTORY_WORLD_DIST_SCALE:-0.5}"
  fi
  export VICTORY_LOW_SHADOWS="${VICTORY_LOW_SHADOWS:-1024}"
  export VICTORY_SHADOW_CASCADES="${VICTORY_SHADOW_CASCADES:-2}"
  export VICTORY_GRASS_SHADOWS="${VICTORY_GRASS_SHADOWS:-0}"
  export VICTORY_SHADOW_EXTRAS="${VICTORY_SHADOW_EXTRAS:-0}"
  export VICTORY_TREE_TESS="${VICTORY_TREE_TESS:-0}"
fi

if [[ "$preload" -eq 1 ]]; then
  "$ROOT/tools/macos/preload.sh" --exe "$exe" --host "$VICTORY_HOST" "${preload_args[@]}"
fi

if [[ "$preload_only" -eq 1 ]]; then
  exit 0
fi

exec tools/macos/victory.sh run --console series-s --execute "$exe" "${extra_args[@]}"
