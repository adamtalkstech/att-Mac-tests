#!/bin/zsh
source "${0:A:h:h}/Tools/att-card.zsh" 2>/dev/null || source "${0:A:h}/att-card.zsh" 2>/dev/null || { att_card_start() { print "\n===== $* ====="; }; att_card_end() { :; }; att_cooldown() { :; }; }
# =============================================================================
#  lmstudio-bench.sh  v2.1  -  Adam Talks Tech local AI test suite
# =============================================================================
#  Runs every local AI test prompt through LM Studio's local server with the
#  same settings every time. Logs TTFT, tok/s, tokens, peak memory, swap,
#  watts, tokens per watt and heat. Every prompt runs 3 times (median kept).
#
#  USAGE (Terminal):
#    zsh lmstudio-bench.sh info        Mac + versions, finds test files/models/tools
#    zsh lmstudio-bench.sh gemma       Test 1  Gemma 3 4B   (Roman + Apple)
#    zsh lmstudio-bench.sh qwen9b      Test 2  Qwen 3.5 9B  (transcripts A/B/C + Roman 10)
#    zsh lmstudio-bench.sh qwen27b     Test 3  Qwen3.8 27B 4-bit RAM wall test
#    zsh lmstudio-bench.sh ladder      Bonus   27B at 4/5/6/8-bit, Roman 10 tok/s
#    zsh lmstudio-bench.sh moe         Test 4  MoE model (30B-class, ~3B active)
#    zsh lmstudio-bench.sh coding      Test 5  fixed coding task, time to finish
#    zsh lmstudio-bench.sh agents      Test 6  1 request vs 4 at once (total tok/s)
#    zsh lmstudio-bench.sh whisper     Test 7  transcribe stream audio: GPU vs Neural Engine
#    zsh lmstudio-bench.sh llamabench  Check   standard llama.cpp numbers (pp512/tg128)
#    zsh lmstudio-bench.sh core        Tests 1-3 + ladder (the sheet columns)
#    zsh lmstudio-bench.sh all         Everything above, in that order
#
#  OPTIONAL SETTINGS (put in front of the command):
#    LABEL="M5 Pro PROLED"   name used in results files
#    RUNS=3                  runs per prompt, median kept (RUNS=1 for a quick pass)
#    COOLDOWN=20             seconds to rest between runs
#    PURGE=0  POWER=0        skip cold-cache loads / watts (no password prompt)
#    RESULTS_DIR=...   override (default: Adam Talks Tech Tests/Results/<Mac>/LM Studio)
#
#  NEEDS: LM Studio opened once (so lms exists), the test models and text files
#  next to this script / Desktop / Downloads / a connected drive. Laptops on power.
#  Whisper needs the whisper-test folder (run whisper-coreml-setup.sh once, on one Mac).
#  llamabench needs: brew install llama.cpp
# =============================================================================

zmodload zsh/datetime

# ---------- Settings (same on every Mac) ----------
PORT=${PORT:-1234}
API="http://localhost:$PORT"
SCRIPT_DIR=${0:A:h}
PROMPT_DIR=${PROMPT_DIR:-$SCRIPT_DIR}
# Results: inside the test folder like the other ATT scripts (Results/<Mac>/LM Studio),
# falls back to the Desktop if the script isn't inside "Adam Talks Tech Tests".
ROOT=$SCRIPT_DIR
while [[ $ROOT != / && ${ROOT:t} != "Adam Talks Tech Tests" ]]; do ROOT=${ROOT:h}; done
if [[ $ROOT == / ]]; then
  RESULTS_DIR=${RESULTS_DIR:-"$HOME/Desktop/LM Studio Results"}; ALL_DIR=${ALL_DIR:-$RESULTS_DIR}
else
  _MACNAME=$(scutil --get ComputerName 2>/dev/null); _MACNAME=${_MACNAME:-$(hostname -s)}
  RESULTS_DIR=${RESULTS_DIR:-"$ROOT/Results/$_MACNAME/LM Studio"}; ALL_DIR=${ALL_DIR:-"$ROOT/Results"}
fi
RUNS=${RUNS:-3}
COOLDOWN=${COOLDOWN:-20}
TEMP=${TEMP:-0}                   # 0 = same output every run, so token counts match across Macs
LOAD_TIMEOUT=${LOAD_TIMEOUT:-600} # load still going after 10 min = Won't load
GEN_TIMEOUT=${GEN_TIMEOUT:-1500}  # one prompt still going after 25 min = Swaps
WARM_TIMEOUT=${WARM_TIMEOUT:-300}
SWAP_FLAG_GB=${SWAP_FLAG_GB:-0.5} # more new swap than this during a run = "Swaps"
PURGE=${PURGE:-1}
POWER=${POWER:-1}
AGENTS=${AGENTS:-4}

GEMMA_CTX=${GEMMA_CTX:-8192}
GEMMA_MAX=${GEMMA_MAX:-4096}      # cap so "don't stop" can't run forever
QWEN_CTX_AB=8192
QWEN_CTX_C=32768
QWEN_MAX=${QWEN_MAX:-4096}
CODE_MAX=${CODE_MAX:-4096}

# Models are found by name. Force one with GEMMA_MODEL=, QWEN9_MODEL=, QWEN27_MODEL=,
# MOE_MODEL=, CODE_MODEL= (exact key from "info").
GEMMA_PATTERN='gemma-3-4b-it-GGUF'   # Nov 20 2026: lock to the Q4_K_M GGUF build on every Mac (the MLX qat build gives different output)
QWEN9_PATTERN='qwen3\.5-9b-mlx-4bit';   QWEN9_LOOSE='qwen3\.5-9b'
QWEN27_PATTERN='qwen3\.8-27b-mlx-4bit'; QWEN27_LOOSE='qwen3\.8-27b'
MOE_PATTERN=${MOE_PATTERN:-'30b-a3b'}
LADDER_BITS=(4 5 6 8)

ROMAN50="Write a detailed, 50-paragraph essay explaining the historical significance of the Roman Empire on modern law, philosophy, and architecture. Be verbose and do not stop until you run out of tokens."
ROMAN10="Write exactly 10 paragraphs about the history of the Roman Empire, from its founding to the fall of the Western Empire."
SUMMARY_Q="Summarize this livestream. Give me the 5 main topics, every viewer question with my answer in one line, and every product I recommended."
CODE_PROMPT="Write a complete, single-file Python command-line to-do app. It needs add, list, done and delete commands, saves tasks to a JSON file next to the script, uses argparse, and handles a missing or corrupt file without crashing. Include docstrings, type hints and a short usage example at the end. Output only the code."
APPLE_FILE="LM Studio Gemma - Apple prompt (paste all)"
TRANSCRIPT_A="Qwen test A_short_10min"
TRANSCRIPT_B="Qwen test B_medium_30min"
TRANSCRIPT_C="Qwen test C_full_stream"
WHISPER_AUDIO=${WHISPER_AUDIO:-"Whisper test audio"}   # wav or mp3 of a stream, next to this script
# whisper.cpp kit: the "whisper-test" folder made once by whisper-coreml-setup.sh (GPU + Core ML builds)

# ---------- Plumbing ----------
LMS=$(command -v lms 2>/dev/null); [[ -z $LMS ]] && LMS="$HOME/.lmstudio/bin/lms"
AUTH=(); [[ -n $LM_API_TOKEN ]] && AUTH=(-H "Authorization: Bearer $LM_API_TOKEN")
TMP=$(mktemp -d /tmp/lmsbench.XXXXXX)
typeset -gA RES_STATUS RES_TTFT RES_TPS RES_OUT RES_IN RES_PMEM RES_SWAP RES_LOAD RES_W RES_TPW RES_TOTAL RES_THERM
SAMPLER_PID=""; SUDO_KEEP=""; HAVE_SUDO=0; COLD_NEXT=0; POWER_ON=0
SHEET_LINES=(); EXTRA_LINES=()

say()  { print -r -- "$*" | tee -a "$REPORT"; }
warn() { print -r -- "  !! $*" | tee -a "$REPORT" >&2; }
die()  { print -r -- "ERROR: $*" >&2; cleanup; exit 1; }
fmt()  { if [[ -n $1 && $1 != null && $1 != "-" ]]; then printf "%.2f" "$1"; else print -n -- "-"; fi; }
getv() { local n="${1}[${2}]"; print -r -- "${(P)n}"; }   # getv ARRAY key
median() { print -l -- "$@" | grep -E '^[0-9.]+$' | sort -g | awk '{a[NR]=$1}
  END{ if(NR==0) exit; if(NR%2) print a[(NR+1)/2]; else printf "%.4f\n", (a[NR/2]+a[NR/2+1])/2 }'; }
maxof()  { print -l -- "$@" | grep -E '^[0-9.]+$' | sort -g | tail -1; }

cleanup() {
  [[ -n $SAMPLER_PID ]] && kill $SAMPLER_PID 2>/dev/null
  (( POWER_ON )) && sudo -n pkill -x powermetrics 2>/dev/null
  [[ -n $SUDO_KEEP ]] && kill $SUDO_KEEP 2>/dev/null
  [[ -x $LMS ]] && "$LMS" unload --all >/dev/null 2>&1
  rm -rf "$TMP"
}
trap 'print; say "Stopped early."; cleanup; exit 130' INT TERM

# ---------- Mac info ----------
gather_info() {
  local hw=$(system_profiler SPHardwareDataType 2>/dev/null)
  MAC_NAME=$(scutil --get ComputerName 2>/dev/null)
  LABEL=${LABEL:-$MAC_NAME}
  MODEL_NAME=$(print -r -- "$hw" | awk -F': ' '/Model Name/{print $2; exit}')
  MODEL_ID=$(print -r -- "$hw" | awk -F': ' '/Model Identifier/{print $2; exit}')
  CHIP=$(print -r -- "$hw" | awk -F': ' '/Chip/{print $2; exit}')
  CPU_CORES=$(print -r -- "$hw" | awk -F': ' '/Total Number of Cores/{print $2; exit}')
  GPU_CORES=$(system_profiler SPDisplaysDataType 2>/dev/null | awk -F': ' '/Total Number of Cores/{print $2; exit}')
  RAM_GB=$(( $(sysctl -n hw.memsize) / 1073741824 ))
  GPU_LIMIT_MB=$(sysctl -n iogpu.wired_limit_mb 2>/dev/null)
  MACOS="macOS $(sw_vers -productVersion) ($(sw_vers -buildVersion))"
  LMS_APP=$(defaults read "/Applications/LM Studio.app/Contents/Info.plist" CFBundleShortVersionString 2>/dev/null)
  LMS_CLI=$("$LMS" version 2>/dev/null | grep -v '^\s*$' | tail -1)
  LMS_RUNTIMES=$("$LMS" runtime ls 2>/dev/null | grep -iE 'mlx|llama' | sed 's/^ *//' | tr '\n' ';' | sed 's/;$//')
  POWER_SRC=$(pmset -g batt 2>/dev/null | head -1 | sed -E "s/.*'(.*)'.*/\1/")
  LPM=$(pmset -g 2>/dev/null | awk '/lowpowermode/{print $2}')
  PAGE=$(vm_stat | awk '/page size of/{for(i=1;i<=NF;i++) if($i=="of"){print $(i+1); exit}}')
  [[ -z $PAGE ]] && PAGE=16384
}

print_info() {
  say "Mac:        $LABEL  ($MODEL_NAME, $MODEL_ID)"
  say "Chip:       $CHIP   CPU cores: ${CPU_CORES:--}   GPU cores: ${GPU_CORES:--}"
  local lim="macOS default"; [[ -n $GPU_LIMIT_MB && $GPU_LIMIT_MB != 0 ]] && lim="${GPU_LIMIT_MB} MB (changed from default!)"
  say "Memory:     ${RAM_GB} GB   GPU memory limit: $lim"
  say "OS:         $MACOS"
  say "LM Studio:  app ${LMS_APP:-?}   lms: ${LMS_CLI:-?}"
  [[ -n $LMS_RUNTIMES ]] && say "Runtimes:   $LMS_RUNTIMES"
  say "Power:      ${POWER_SRC:-?}   Low Power Mode: ${LPM:-?}"
  say "Settings:   temp $TEMP, $RUNS runs per prompt (median), fresh model load + new chat every run, cooldown ${COOLDOWN}s"
}

preflight() {
  local problems=0
  if [[ $POWER_SRC == *Battery* ]]; then warn "Running on battery. Plug in for fair results."; problems=1; fi
  if [[ $LPM == 1 ]]; then warn "Low Power Mode is ON. Turn it off in System Settings > Battery."; problems=1; fi
  [[ -n $GPU_LIMIT_MB && $GPU_LIMIT_MB != 0 ]] && { warn "GPU memory limit was changed (iogpu.wired_limit_mb=$GPU_LIMIT_MB). Results won't match a stock Mac."; problems=1; }
  local apps=$(osascript -e 'tell application "System Events" to get name of (processes where background only is false)' 2>/dev/null \
    | tr ',' '\n' | sed 's/^ *//' | grep -vE '^(Finder|Terminal|iTerm2|LM Studio|Ghostty|Warp)$' | tr '\n' ',' | sed 's/,$//; s/,/, /g')
  [[ -n $apps ]] && warn "Other apps open: $apps  (close them for clean memory and power numbers)"
  if (( problems )); then say "  Continuing in 15 seconds. Ctrl-C to stop."; sleep 15; fi
}

# ---------- Memory, swap, power, heat ----------
mem_used() {  # GB, close to Activity Monitor "Memory Used" (app + wired + compressed)
  vm_stat | awk -v ps=$PAGE '/^Anonymous pages/{a=$NF} /^Pages purgeable/{p=$NF}
    /^Pages wired down/{w=$NF} /^Pages occupied by compressor/{c=$NF}
    END{printf "%.2f", (a-p+w+c)*ps/1073741824}'
}
swap_used() { # GB
  sysctl -n vm.swapusage | awk '{for(i=1;i<=NF;i++) if($i=="used"){v=$(i+2); u=substr(v,length(v),1); n=v+0;
    if(u=="G")n*=1024; if(u=="K")n/=1024; printf "%.2f", n/1024; exit}}'
}
pressure_level() { sysctl -n kern.memorystatus_vm_pressure_level 2>/dev/null || print 1; }
pressure_name() { case $1 in 4) print Critical;; 2) print Warning;; *) print Normal;; esac; }

start_sampler() {
  : > "$TMP/samples"
  { trap - INT TERM; while true; do print -r -- "$(mem_used) $(swap_used) $(pressure_level)" >> "$TMP/samples"; sleep 0.5; done } &
  SAMPLER_PID=$!
}
stop_sampler() {
  [[ -n $SAMPLER_PID ]] && { kill $SAMPLER_PID 2>/dev/null; wait $SAMPLER_PID 2>/dev/null; }
  SAMPLER_PID=""
  read PEAK_MEM PEAK_SWAP PEAK_PRESS < <(awk 'NR==1{m=$1;s=$2;p=$3} {if($1>m)m=$1; if($2>s)s=$2; if($3>p)p=$3}
    END{printf "%.2f %.2f %d\n", m+0, s+0, p+0}' "$TMP/samples")
}

# Watts come from powermetrics (needs the password). CPU + GPU + Neural Engine.
start_power() {
  AVG_W=""; ANE_W=""; THERM=""
  (( HAVE_SUDO && POWER == 1 )) || return
  sudo -n pkill -x powermetrics 2>/dev/null
  # Nov 22: ask for the Neural Engine sampler too (ANE watts read 0 without it on macOS 27); fall back if this macOS doesn't have it
  if [[ -z $PM_SAMPLERS ]]; then
    PM_SAMPLERS=cpu_power,gpu_power,thermal
    sudo -n powermetrics --samplers cpu_power,gpu_power,ane_power,thermal -n 1 -i 200 >/dev/null 2>&1 && PM_SAMPLERS=cpu_power,gpu_power,ane_power,thermal
  fi
  sudo -n powermetrics --samplers $PM_SAMPLERS -i 1000 > "$TMP/power" 2>/dev/null &
  POWER_ON=1
}
stop_power() {
  (( POWER_ON )) || return
  sudo -n pkill -x powermetrics 2>/dev/null; sleep 0.3; POWER_ON=0
  AVG_W=$(awk '/Combined Power/{for(i=1;i<=NF;i++) if($i ~ /^[0-9.]+$/){s+=$i; n++; break}}
    END{if(n) printf "%.1f", s/n/1000}' "$TMP/power")
  ANE_W=$(awk '/^ANE Power/{for(i=1;i<=NF;i++) if($i ~ /^[0-9.]+$/){s+=$i; n++; break}}
    END{if(n) printf "%.2f", s/n/1000}' "$TMP/power")
  THERM=$(awk -F': ' '/pressure level/{l=$2; r=(l~/Trapping|Sleeping/)?4:(l~/Heavy/)?3:(l~/Moderate/)?2:1; if(r>m){m=r; w=l}}
    END{print w}' "$TMP/power")
}

# ---------- LM Studio ----------
ensure_server() {
  [[ -x $LMS ]] || die "Can't find the lms tool. Open LM Studio once, then run: ~/.lmstudio/bin/lms bootstrap"
  if ! curl -sf -m 5 "${AUTH[@]}" "$API/api/v1/models" >/dev/null 2>&1; then
    print "Starting LM Studio server on port $PORT..."
    "$LMS" server start --port $PORT >/dev/null 2>&1
    local i
    for i in {1..30}; do
      curl -sf -m 3 "${AUTH[@]}" "$API/api/v1/models" >/dev/null 2>&1 && return 0
      sleep 2
    done
    die "LM Studio server didn't start. Open LM Studio > Developer and turn on the server, then rerun."
  fi
}

models_json() { curl -s -m 15 "${AUTH[@]}" "$API/api/v1/models"; }

# Nov 30: once all four 27B builds are on a Mac, LM Studio groups them as ONE model with "Variants (4)", so the
# per-build path/key no longer matches and every rung read "not downloaded" (M6 32GB). Look inside the variants.
# Nov 30 10:40 PM: on the M6 32GB, LM Studio 0.4.28 shows the four 27B builds as ONE model, "qwen/qwen3.8-27b",
# with variants @4bit/@5bit/@6bit/@8bit, but its loader refuses every variant name and the plain name only loads
# the default (4-bit). The grouping comes from a hub manifest (publisher "qwen", path qwen/qwen3.8-27b), not the
# model files. Move that manifest folder aside (nothing deleted: ~/.lmstudio/parked-hub), restart LM Studio, and
# the four builds come back as separate models, like on the M5 Maxes. Put it back with: zsh att-models.zsh unpark-hub
ungroup_27b() {
  local grouped
  grouped=$(models_json | jq -r '[.models[]? | select((.key // "") | test("qwen3\\.8-27b"; "i")) | select((.variants // []) | length > 1)] | length' 2>/dev/null)
  [[ ${grouped:-0} -gt 0 ]] || return 0
  say "  LM Studio groups the 27B builds into one model (variants). Splitting them so each build can be loaded..."
  local f d moved=0 PH="$HOME/.lmstudio/parked-hub"
  for f in $HOME/.lmstudio/hub/**/(model.yaml|manifest.json)(N.) $HOME/.lmstudio/models/qwen/**/(model.yaml|manifest.json)(N.); do
    grep -qi "qwen3.8-27b" "$f" 2>/dev/null || continue
    d=${f:h}; local tgt="$PH${d#$HOME/.lmstudio}"; [[ -e $tgt ]] && tgt="${tgt}.$(date +%s)"
    mkdir -p "${tgt:h}"; mv "$d" "$tgt" 2>/dev/null && { say "    set aside: ${d#$HOME/} -> ${tgt#$HOME/}"; moved=1; }
  done
  if (( ! moved )); then say "    !! couldn't find the file that groups them (looked in ~/.lmstudio/hub). Photo this for Claude."; return 1; fi
  "$LMS" server stop >/dev/null 2>&1; osascript -e 'quit app "LM Studio"' >/dev/null 2>&1
  local i; for i in {1..30}; do pgrep -xq "LM Studio" || break; sleep 1; done
  open -ga "LM Studio"; sleep 15; ensure_server
  grouped=$(models_json | jq -r '[.models[]? | select((.key // "") | test("qwen3\\.8-27b"; "i")) | select((.variants // []) | length > 1)] | length' 2>/dev/null)
  if [[ ${grouped:-0} -gt 0 ]]; then say "    !! still grouped after the restart. Photo this for Claude."; return 1; fi
  say "    done: the 4/5/6/8-bit builds are separate models again."
}

resolve_variant() { # $1=override  $2=base pattern (qwen3\.8-27b)  $3=bits  -> a key LM Studio actually loads
  [[ -n $1 ]] && { print -r -- "$1"; return 0; }
  # Nov 30 9:45 PM: "qwen/qwen3.8-27b@4bit" -> "not found in downloaded models" (LM Studio 0.4.28). So don't guess:
  # collect every name LM Studio reports for this build (keys, variant names, paths, from the API and lms ls),
  # plus the old per-build names, and keep the first one LM Studio really loads.
  local b=$3 c r tried=() cands=()
  local pat="(${2}).*(^|[^0-9])${b}[-_ ]?bit"
  cands+=("${(@f)$( { models_json; "$LMS" ls --json 2>/dev/null; } | jq -r --arg p "$pat" '.. | strings | select(test($p; "i"))' 2>/dev/null)}")
  cands+=("${(@f)$(resolve_model "" "${2}-mlx-${b}bit")}")
  [[ $b == 4 ]] && cands+=("${(@f)$( { models_json | jq -r '.models[]?.key // empty'; "$LMS" ls --json 2>/dev/null | jq -r '.. | .modelKey? // empty'; } 2>/dev/null | grep -iE "${2}\$")}")
  cands+=("lmstudio-community/Qwen3.8-27B-MLX-${b}bit" "lmstudio-community/qwen3.8-27b-mlx-${b}bit" "qwen3.8-27b-mlx-${b}bit" \
          "qwen3.8-27b@${b}bit" "qwen/qwen3.8-27b@${b}-bit" "qwen3.8-27b@${b}-bit" "qwen/qwen3.8-27b:${b}bit")
  for c in $cands; do
    [[ -z $c || ${tried[(Ie)$c]} -gt 0 ]] && continue; tried+=("$c")
    [[ $c == /* ]] && continue   # full file paths can't be loaded by name
    jq -n --arg m "$c" '{model:$m, context_length:2048}' > "$TMP/probe.json"
    r=$(curl -s -m 300 "${AUTH[@]}" -H 'Content-Type: application/json' -d @"$TMP/probe.json" "$API/api/v1/models/load")
    "$LMS" unload --all >/dev/null 2>&1
    if [[ $(jq -r '.status // empty' <<<"$r" 2>/dev/null) == loaded ]]; then print -r -- "$c"; return 0; fi
    # a model that IS found but too big for this Mac still counts: let the real test record Won't load / Swaps
    if ! grep -qi "not found" <<<"$r"; then print -r -- "$c"; return 0; fi
  done
  print -r -- "  (tried: ${(j:, :)tried})" >> "$REPORT" 2>/dev/null
  if [[ -z $LADDER_DUMPED ]]; then LADDER_DUMPED=1
    { print "  --- LM Studio API /api/v1/models (27B entries) ---"
      models_json | jq -c '[.models[]? | select(tostring | test("27b"; "i"))]' 2>&1 | head -c 4000; print
      print "  --- lms ls --json (27B entries) ---"
      "$LMS" ls --json 2>&1 | jq -c '[(if type=="array" then . else (.models // .llms // []) end)[] | select(tostring | test("27b"; "i"))]' 2>&1 | head -c 4000; print
      print "  --- last probe reply ---"; print -r -- "$r" | head -c 600; print
    } >> "$REPORT" 2>/dev/null
  fi
  return 1
}

resolve_model() { # $1=override  $2=pattern  -> LM Studio model key
  [[ -n $1 ]] && { print -r -- "$1"; return 0; }
  local key
  key=$("$LMS" ls --json 2>/dev/null | jq -r --arg p "$2" '
      (if type=="array" then . else (.models // .llms // []) end)
      | [ .[] | select((((.path // "") + " " + (.modelKey // .key // "")) | test($p; "i"))) ][0]
      | (.modelKey // .key) // empty' 2>/dev/null)
  if [[ -z $key ]]; then
    key=$(models_json | jq -r --arg p "$2" '
      [ .models[]? | select(.type=="llm")
        | ([.key, .display_name] + (.variants // [])) | map(select(. != null))
        | map(select(test($p; "i"))) | .[] ][0] // empty' 2>/dev/null)
  fi
  [[ -n $key ]] && print -r -- "$key"
}

model_meta() {
  models_json | jq -r --arg k "$1" '
    [ .models[]? | select(.key==$k or ((.variants // []) | index($k))) ][0]
    | if . == null then "?" else
      "\(.display_name) | \(.format // "?") | \(.quantization.name // "?") | \((.size_bytes // 0)/1e9*100|floor/100) GB" end' 2>/dev/null
}

reasoning_off_ok() {
  models_json | jq -e --arg k "$1" '
    [ .models[]? | select(.key==$k or ((.variants // []) | index($k))) ][0]
    | (.capabilities.reasoning.allowed_options // []) | index("off")' >/dev/null 2>&1
}

load_model() { # $1=key $2=context -> LOAD_S, INSTANCE, LOAD_ERR
  LOAD_S=""; INSTANCE=""; LOAD_ERR=""
  "$LMS" unload --all >/dev/null 2>&1
  sleep 2
  if (( COLD_NEXT )); then
    if (( HAVE_SUDO )) && sudo -n purge 2>/dev/null; then LOAD_NOTE="cold load (cache purged)"; else LOAD_NOTE="warm load"; fi
    COLD_NEXT=0
  fi
  jq -n --arg m "$1" --argjson c "$2" '{model:$m, context_length:$c, echo_load_config:true}' > "$TMP/load.json"
  local resp rc
  resp=$(curl -s -m $LOAD_TIMEOUT "${AUTH[@]}" -H 'Content-Type: application/json' -d @"$TMP/load.json" "$API/api/v1/models/load")
  rc=$?
  if (( rc == 28 )); then
    LOAD_ERR="load still going after ${LOAD_TIMEOUT}s"; "$LMS" unload --all >/dev/null 2>&1; return 1
  fi
  if [[ $(jq -r '.status // empty' <<<"$resp" 2>/dev/null) == loaded ]]; then
    LOAD_S=$(jq -r '.load_time_seconds // empty' <<<"$resp")
    INSTANCE=$(jq -r '.instance_id // empty' <<<"$resp"); [[ -z $INSTANCE ]] && INSTANCE=$1
    local got_ctx=$(jq -r '.load_config.context_length // empty' <<<"$resp")
    [[ -n $got_ctx && $got_ctx != $2 ]] && warn "Asked for ${2} context, LM Studio loaded ${got_ctx}"
    return 0
  fi
  LOAD_ERR=$(jq -r '(.error.message // .error // .message // .) | tostring' <<<"$resp" 2>/dev/null | head -c 300)
  [[ -z $LOAD_ERR ]] && LOAD_ERR="no response (curl exit $rc)"
  "$LMS" unload --all >/dev/null 2>&1
  return 1
}

# THINKING OFF FOR QWEN (Nov 20 2026): LM Studio's API ignores every "thinking off"
# switch for Qwen 3.5 / 3.8 (LM Studio bug tracker #1990). So for Qwen models the
# prompt goes to LM Studio's raw text endpoint (/api/v0/completions, same stats:
# tokens/s and time to first token) already written in Qwen's own chat format,
# ending with the empty think block that Qwen's template uses for thinking off:
#   <|im_start|>user ... <|im_end|> <|im_start|>assistant <think></think>
# Same words, same model, no thinking. QWEN_THINK=1 puts it back to the old way.
QWEN_THINK=${QWEN_THINK:-0}
is_qwen() { [[ ${(L)1} == *qwen* ]] && (( ! QWEN_THINK )); }

make_payload() { # out model file question reasoning maxtokens
  if is_qwen "$2"; then
    jq -n --arg m "$2" --rawfile f "$3" --arg q "$4" --argjson mx "$6" --argjson t "$TEMP" '
      (if $f == "" then $q elif $q == "" then $f else ($f | rtrimstr("\n")) + "\n" + $q end) as $in
      | { model: $m,
          prompt: ("<|im_start|>user\n" + $in + "<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n"),
          max_tokens: $mx, temperature: $t, stream: false,
          stop: ["<|im_end|>", "<|endoftext|>"] }' > "$1"
    return
  fi
  jq -n --arg m "$2" --rawfile f "$3" --arg q "$4" --arg r "$5" --argjson mx "$6" --argjson t "$TEMP" '
    { model: $m,
      input: (if $f == "" then $q elif $q == "" then $f else ($f | rtrimstr("\n")) + "\n" + $q end),
      store: false, temperature: $t, max_output_tokens: $mx }
    + (if $r == "" then {} else {reasoning: $r} end)' > "$1"
}
endpoint_for() { jq -e 'has("prompt")' "$1" >/dev/null 2>&1 && print "$API/api/v0/completions" || print "$API/api/v1/chat"; }

parse_resp() { # $1=response file $2=curl rc $3=timeout -> R_* vars
  R_TTFT=""; R_TPS=""; R_IN=""; R_OUT=""; R_REASON_TOK=""; R_ERR=""
  if (( $2 == 28 )); then R_STATUS=TIMEOUT; R_ERR="still running after ${3}s"; return 1; fi
  if jq -e '.stats.time_to_first_token' "$1" >/dev/null 2>&1; then   # /api/v0/completions (Qwen, thinking off)
    R_STATUS=OK
    R_TTFT=$(jq -r '.stats.time_to_first_token // empty' "$1")
    R_TPS=$(jq -r '.stats.tokens_per_second // empty' "$1")
    R_IN=$(jq -r '.usage.prompt_tokens // empty' "$1")
    R_OUT=$(jq -r '.usage.completion_tokens // empty' "$1")
    # if the model still wrote a think block, count it as thinking (flagged on the card)
    R_REASON_TOK=$(jq -r '.choices[0].text // "" | if test("</think>") then "yes" else "0" end' "$1")
    return 0
  fi
  if jq -e '.stats' "$1" >/dev/null 2>&1; then
    R_STATUS=OK
    R_TTFT=$(jq -r '.stats.time_to_first_token_seconds // empty' "$1")
    R_TPS=$(jq -r '.stats.tokens_per_second // empty' "$1")
    R_IN=$(jq -r '.stats.input_tokens // empty' "$1")
    R_OUT=$(jq -r '.stats.total_output_tokens // empty' "$1")
    R_REASON_TOK=$(jq -r '.stats.reasoning_output_tokens // 0' "$1")
    return 0
  fi
  R_STATUS=ERROR
  R_ERR=$(jq -r '(.error.message // .error // .) | tostring' "$1" 2>/dev/null | head -c 300)
  [[ -z $R_ERR ]] && R_ERR="no response (curl exit $2)"
  return 1
}

chat() { # $1=payload $2=timeout $3=quiet
  local tick="" rc
  if [[ -z $3 ]]; then
    { trap - INT TERM; local n=0; while sleep 1; do (( ++n % 15 == 0 )) && printf "\r        running... %ds " $n; done } &
    tick=$!
  fi
  curl -s -m $2 "${AUTH[@]}" -H 'Content-Type: application/json' -d @"$1" "$(endpoint_for "$1")" -o "$TMP/resp.json"
  rc=$?
  [[ -n $tick ]] && { kill $tick 2>/dev/null; wait $tick 2>/dev/null; printf "\r\033[K"; }
  parse_resp "$TMP/resp.json" $rc $2
}

# ---------- One run: fresh load, warm-up, measured prompt ----------
run_once() { # key ctx file question reasoning maxtok -> R_*, RUN_ST, RUN_NOTE, PEAK_*, SWAP_ADD, AVG_W, THERM
  local key=$1 ctx=$2 file=$3 q=$4 reason=$5 mx=$6 base_swap
  RUN_NOTE=""; LOAD_NOTE=""; AVG_W=""; THERM=""
  base_swap=$(swap_used); BASE_MEM=$(mem_used)
  start_sampler
  if ! load_model "$key" "$ctx"; then
    stop_sampler; RUN_ST="WON'T LOAD"; RUN_NOTE=$LOAD_ERR
    R_TTFT=""; R_TPS=""; R_IN=""; R_OUT=""
  else
    make_payload "$TMP/warm.json" "$INSTANCE" /dev/null "Reply with the word OK." "$reason" 8
    if ! chat "$TMP/warm.json" $WARM_TIMEOUT quiet && [[ $R_STATUS == TIMEOUT ]]; then
      stop_sampler; RUN_ST="SWAPS"; RUN_NOTE="warm-up alone took over ${WARM_TIMEOUT}s"
      R_TTFT=""; R_TPS=""; R_IN=""; R_OUT=""
    else
      make_payload "$TMP/prompt.json" "$INSTANCE" "$file" "$q" "$reason" "$mx"
      start_power
      chat "$TMP/prompt.json" $GEN_TIMEOUT
      stop_power
      stop_sampler
      case $R_STATUS in
        OK)      RUN_ST=OK ;;
        TIMEOUT) RUN_ST="SWAPS"; RUN_NOTE=$R_ERR ;;
        *)       RUN_ST=ERROR; RUN_NOTE=$R_ERR ;;
      esac
      [[ -n $R_OUT && $R_OUT == $mx ]] && RUN_NOTE="${RUN_NOTE:+$RUN_NOTE; }hit ${mx}-token cap"
      [[ -n $R_REASON_TOK && $R_REASON_TOK != 0 ]] && RUN_NOTE="${RUN_NOTE:+$RUN_NOTE; }WARNING thinking was on (${R_REASON_TOK} reasoning tokens)"
    fi
  fi
  "$LMS" unload --all >/dev/null 2>&1
  SWAP_ADD=$(awk -v a=$PEAK_SWAP -v b=$base_swap 'BEGIN{d=a-b; if(d<0)d=0; printf "%.2f", d}')
  if [[ $RUN_ST == OK ]] && { awk -v d=$SWAP_ADD -v f=$SWAP_FLAG_GB 'BEGIN{exit !(d>f)}' || (( PEAK_PRESS >= 4 )); }; then
    RUN_ST="SWAPS"; RUN_NOTE="${RUN_NOTE:+$RUN_NOTE; }finished but swapped ${SWAP_ADD} GB"
  fi
  [[ -n $LOAD_NOTE ]] && RUN_NOTE="${RUN_NOTE:+$RUN_NOTE; }$LOAD_NOTE"
  R_TOTAL=""
  [[ -n $R_TPS && -n $R_OUT && -n $R_TTFT ]] && R_TOTAL=$(awk -v t=$R_TTFT -v o=$R_OUT -v s=$R_TPS 'BEGIN{ if(s>0) printf "%.2f", t + o/s }')
}

# ---------- One prompt, RUNS times, median kept ----------
# run_prompt <test> <label> <key> <context> <file or /dev/null> <question> <reasoning> <max tokens>
run_prompt() {
  local test=$1 label=$2 key=$3 ctx=$4 file=$5 q=$6 reason=$7 mx=$8
  local k="$test:$label" i st="" first_load="" w_txt r
  local ttfts=() tpss=() outs=() ins=() mems=() swaps=() watts=() totals=() therm="" therm_r=0
  say ""
  say "  > $label   (context $ctx, $RUNS runs)"
  for (( i = 1; i <= RUNS; i++ )); do
    run_once "$key" "$ctx" "$file" "$q" "$reason" "$mx"
    (( i == 1 )) && first_load=$LOAD_S
    w_txt=""; [[ -n $AVG_W ]] && w_txt="  ${AVG_W} W"
    say "      run $i: $RUN_ST  TTFT $(fmt $R_TTFT)s  $(fmt $R_TPS) tok/s  ${R_OUT:--} tokens  peak ${PEAK_MEM} GB  swap +${SWAP_ADD} GB${w_txt}${THERM:+  heat $THERM}"
    [[ -n $RUN_NOTE ]] && say "             $RUN_NOTE"
    print -r -- "$LABEL,$CHIP,$RAM_GB,$test,\"$key\",$label,$ctx,$i,$RUN_ST,$R_TTFT,$R_TPS,$R_IN,$R_OUT,$R_TOTAL,$LOAD_S,$BASE_MEM,$PEAK_MEM,$SWAP_ADD,$(pressure_name $PEAK_PRESS),$AVG_W,$THERM,\"${RUN_NOTE//\"/}\"" | tee -a "$CSV" >> "$ALL_CSV"
    mems+=($PEAK_MEM); swaps+=($SWAP_ADD)
    case $RUN_ST in
      "WON'T LOAD") st="WON'T LOAD"; break ;;
      SWAPS)        st="SWAPS" ;;
      OK)           [[ -z $st ]] && st=OK ;;
      ERROR)        [[ -z $st ]] && st=ERRORONLY ;;
    esac
    if [[ $RUN_ST == OK || $RUN_ST == SWAPS ]]; then
      [[ -n $R_TTFT ]] && ttfts+=($R_TTFT)
      [[ -n $R_TPS ]] && tpss+=($R_TPS)
      [[ -n $R_OUT ]] && outs+=($R_OUT)
      [[ -n $R_IN ]] && ins+=($R_IN)
      [[ -n $R_TOTAL ]] && totals+=($R_TOTAL)
      [[ -n $AVG_W ]] && watts+=($AVG_W)
      r=1; case $THERM in *Trapping*|*Sleeping*) r=4;; *Heavy*) r=3;; *Moderate*) r=2;; esac
      (( r > therm_r )) && { therm_r=$r; therm=$THERM; }
    fi
    # a run that timed out from swapping won't get better: don't repeat a 25-minute timeout
    [[ $RUN_ST == SWAPS && -z $R_TPS ]] && { say "      (stopping repeats: this one is swapping too hard)"; break; }
    (( i < RUNS )) && { say "      cooling down ${COOLDOWN}s..."; sleep $COOLDOWN; }
  done
  [[ $st == ERRORONLY ]] && st=ERROR

  local m_ttft=$(median $ttfts) m_tps=$(median $tpss) m_out=$(median $outs) m_in=$(median $ins)
  local m_w=$(median $watts); [[ -n $m_w ]] && m_w=$(printf "%.1f" $m_w)
  local m_total=$(median $totals) tpw=""
  [[ -n $m_w && -n $m_tps ]] && tpw=$(awk -v s=$m_tps -v w=$m_w 'BEGIN{ if(w>0) printf "%.2f", s/w }')
  RES_STATUS[$k]=$st; RES_TTFT[$k]=$m_ttft; RES_TPS[$k]=$m_tps; RES_OUT[$k]=${m_out%.*}; RES_IN[$k]=${m_in%.*}
  RES_PMEM[$k]=$(maxof $mems); RES_SWAP[$k]=$(maxof $swaps); RES_LOAD[$k]=$first_load
  RES_W[$k]=$m_w; RES_TPW[$k]=$tpw; RES_TOTAL[$k]=$m_total; RES_THERM[$k]=$therm
  say "      MEDIAN: $st  TTFT $(fmt $m_ttft)s  $(fmt $m_tps) tok/s  ${RES_OUT[$k]:--} tokens  peak ${RES_PMEM[$k]:--} GB  swap +${RES_SWAP[$k]:--} GB${m_w:+  ${m_w} W  $(fmt $tpw) tok/s per W}"

  [[ $st == "WON'T LOAD" ]] && return 2
  say "      cooling down ${COOLDOWN}s..."; sleep $COOLDOWN
  return 0
}

# ---------- Helpers ----------
find_file() { # $1 = file name (or start of it). Prints full path.
  local d f
  for d in "$PROMPT_DIR" "$HOME/Desktop" "$HOME/Downloads" /Volumes/*(N); do
    [[ $d == "/Volumes/Macintosh HD"* ]] && continue
    f=$(find "$d" -maxdepth 4 -type f -name "${1}*" ! -name '._*' 2>/dev/null | head -1)
    [[ -n $f ]] && { print -r -- "$f"; return 0; }
  done
  return 1
}
need_file() { local f; f=$(find_file "$1") && { print -r -- "$f"; return 0; }; warn "Can't find \"$1\". Put it next to this script."; return 1; }

test_card() { # $1 test name, $2 key (or ""), $3 details
  say "  ---- TEST CARD (for the video) ----"
  if [[ -n $2 ]]; then say "  $1 | $(model_meta "$2") | key $2"; else say "  $1"; fi
  say "  $3"
  if [[ -n $2 ]]; then say "  $CHIP, ${RAM_GB}GB, $MACOS, LM Studio ${LMS_APP:-?}, temp $TEMP, median of $RUNS runs, fresh load each run"
  else say "  $CHIP, ${RAM_GB}GB, $MACOS"; fi
  say "  ----------------------------------"
}

agg_peak() { # max of RES_PMEM / RES_SWAP for one test
  local arr=$1 prefix=$2 k vals=()
  for k in ${(Pk)arr}; do [[ $k == ${prefix}:* ]] && vals+=($(getv $arr "$k")); done
  local m=$(maxof $vals); print -r -- "${m:--}"
}

cell() { # sheet cell: number, or status text if it didn't finish
  local k=$1 v=$(getv $2 "$1")
  case ${RES_STATUS[$k]} in
    OK)           fmt $v ;;
    SWAPS)        [[ -n $v ]] && print -n "$(fmt $v) (Swaps)" || print -n "Swaps" ;;
    "WON'T LOAD") print -n "Won't load" ;;
    "")           print -n "-" ;;
    *)            print -n "Error" ;;
  esac
}
prefill_cell() { print -n "$(cell "$1:Transcript A" RES_TTFT) / $(cell "$1:Transcript B" RES_TTFT) / $(cell "$1:Transcript C" RES_TTFT)"; }
power_line() { # power summary for one test
  local t=$1 k parts=()
  for k in ${(ko)RES_W}; do
    [[ $k == ${t}:* && -n ${RES_W[$k]} ]] || continue
    parts+=("${k#*:} ${RES_W[$k]} W ($(fmt ${RES_TPW[$k]}) tok/s per W${RES_THERM[$k]:+, heat ${RES_THERM[$k]}})")
  done
  (( ${#parts} )) && EXTRA_LINES+=("$t power: ${(j: | :)parts}")
}

# ---------- Tests ----------
test_gemma() {
  say ""; say "=== TEST 1: Gemma 3 4B ==="
  local key=$(resolve_model "$GEMMA_MODEL" "$GEMMA_PATTERN")
  if [[ -z $key ]]; then
    key=$(resolve_model "" 'gemma-3-4b')
    [[ -z $key ]] && { warn "Gemma 3 4B isn't in LM Studio's model list. Skipping (see the model check at the top)."; return; }
  fi
  # Check the build LM Studio will actually load (it can list MLX and GGUF under one name)
  local meta=$(model_meta "$key")
  if [[ ${(L)meta} == *mlx* && -z $GEMMA_MODEL ]]; then
    warn "LM Studio would load a different Gemma build ($meta), not gemma-3-4b-it-GGUF: NOT comparable, so the test was skipped."
    warn "Plug in the test drive and rerun (the script fetches the GGUF and sets other Gemma builds aside). Run ALLOW_OTHER_GEMMA=1 to run it anyway."
    (( ${ALLOW_OTHER_GEMMA:-0} )) || return
  fi
  test_card "Gemma 3 4B" "$key" "Roman 50-paragraph essay + Apple environment summary, context $GEMMA_CTX, max $GEMMA_MAX tokens"
  run_prompt gemma Roman "$key" $GEMMA_CTX /dev/null "$ROMAN50" "" $GEMMA_MAX
  local apple; if apple=$(need_file "$APPLE_FILE"); then
    run_prompt gemma Apple "$key" $GEMMA_CTX "$apple" "" "" $GEMMA_MAX
  fi
  local t=$'\t'
  SHEET_LINES+=("Main Results  AI-AK (Roman TTFT, tok/s, tokens):${t}$(cell gemma:Roman RES_TTFT)${t}$(cell gemma:Roman RES_TPS)${t}${RES_OUT[gemma:Roman]:--}")
  SHEET_LINES+=("Main Results  AM-AO (Apple TTFT, tok/s, tokens):${t}$(cell gemma:Apple RES_TTFT)${t}$(cell gemma:Apple RES_TPS)${t}${RES_OUT[gemma:Apple]:--}")
  power_line gemma
}

# Transcripts A/B at 8K, Roman 10 at 8K, transcript C at 32K
qwen_suite() { # $1 test id  $2 key
  local test=$1 key=$2 reason="off" fa fb fc first=1
  if ! reasoning_off_ok "$key"; then
    is_qwen "$key" || warn "LM Studio doesn't list a thinking OFF option for this model. Running its default and flagging thinking tokens."
    reason=""
  fi
  fa=$(need_file "$TRANSCRIPT_A"); fb=$(need_file "$TRANSCRIPT_B"); fc=$(need_file "$TRANSCRIPT_C")
  COLD_NEXT=1
  if [[ -n $fa ]]; then run_prompt $test "Transcript A" "$key" $QWEN_CTX_AB "$fa" "$SUMMARY_Q" "$reason" $QWEN_MAX
    (( $? == 2 )) && { say "      Won't load at 8K. Skipping the rest of this test."
      [[ ${(L)LOAD_ERR} == *"insufficient system resources"* || ${(L)LOAD_ERR} == *guardrail* ]] && {
        say "      That was LM Studio's safety limit (model loading guardrails), not the Mac running out."
        say "      Fix: LM Studio Settings > Model loading guardrails > Relaxed (or Off if Relaxed still blocks it)."
        say "      Run this test again, then set it back. Log both: Won't load at that setting, then the result."; }
      return 2; }
    LOAD_FIRST=${RES_LOAD[$test:Transcript A]}; first=0; fi
  if [[ -n $fb ]]; then run_prompt $test "Transcript B" "$key" $QWEN_CTX_AB "$fb" "$SUMMARY_Q" "$reason" $QWEN_MAX
    (( $? == 2 )) && return 2
    (( first )) && { LOAD_FIRST=${RES_LOAD[$test:Transcript B]}; first=0; }; fi
  run_prompt $test "Roman 10" "$key" $QWEN_CTX_AB /dev/null "$ROMAN10" "$reason" $QWEN_MAX
  (( $? == 2 )) && return 2
  (( first )) && LOAD_FIRST=${RES_LOAD[$test:Roman 10]}
  [[ -n $fc ]] && run_prompt $test "Transcript C" "$key" $QWEN_CTX_C "$fc" "$SUMMARY_Q" "$reason" $QWEN_MAX
  # generation speed with a full 23K-token transcript loaded vs the short Roman prompt
  [[ ${RES_STATUS[$test:Transcript C]} == OK && -n ${RES_TPS[$test:Roman 10]} ]] && \
    EXTRA_LINES+=("$test generation speed: short prompt $(fmt ${RES_TPS[$test:Roman 10]}) tok/s -> with full transcript C loaded $(fmt ${RES_TPS[$test:Transcript C]}) tok/s")
  return 0
}

QWEN_CARD="Thinking OFF (Qwen's own no-think format, sent raw to LM Studio). Transcript A/B at 8K context, C at 32K. Prompt: \"$SUMMARY_Q\" Plus Roman 10 paragraphs at 8K."

test_qwen9b() {
  say ""; say "=== TEST 2: Qwen 3.5 9B (MLX 4-bit) ==="
  local key=$(resolve_model "$QWEN9_MODEL" "$QWEN9_PATTERN")
  if [[ -z $key ]]; then
    key=$(resolve_model "" "$QWEN9_LOOSE")
    [[ -n $key ]] && warn "Exact MLX-4bit build not found by name. Using $key - check the size is about 5.95 GB."
  fi
  [[ -z $key ]] && { warn "Qwen 3.5 9B isn't in LM Studio's model list. Skipping (see the model check at the top)."; return; }
  test_card "Qwen 3.5 9B" "$key" "$QWEN_CARD"
  qwen_suite qwen9b "$key"
  local t=$'\t'
  SHEET_LINES+=("New Tests  AX-BA (prefill A/B/C, tok/s, peak memory, swap):${t}$(prefill_cell qwen9b)${t}$(cell "qwen9b:Roman 10" RES_TPS)${t}$(agg_peak RES_PMEM qwen9b) GB${t}$(agg_peak RES_SWAP qwen9b) GB")
  local pw="-"; [[ -n ${RES_W[qwen9b:Roman 10]} ]] && pw="${RES_W[qwen9b:Roman 10]} W / $(fmt ${RES_TPW[qwen9b:Roman 10]})"
  SHEET_LINES+=("New Tests  BM-BN (9B watts / tok/s per W, tok/s with transcript C loaded):${t}${pw}${t}$(cell "qwen9b:Transcript C" RES_TPS)")
  power_line qwen9b
}

test_qwen27b() {
  say ""; say "=== TEST 3: Qwen3.8 27B (MLX 4-bit) - RAM wall ==="
  say "  (If LM Studio's model loading guardrails are on, a model that's too big is refused = Won't load."
  say "   Turn guardrails off in LM Studio settings if you want to see it try and swap instead.)"
  local key=$(resolve_variant "$QWEN27_MODEL" "qwen3\\.8-27b" 4)
  if [[ -z $key ]]; then
    key=$(resolve_model "" "$QWEN27_LOOSE")
    [[ -n $key ]] && warn "Exact MLX-4bit build not found by name. Using $key - check the quant/size."
  fi
  [[ -z $key ]] && { warn "Qwen3.8 27B 4-bit isn't in LM Studio's model list. Skipping (see the model check at the top)."; return; }
  test_card "Qwen3.8 27B 4-bit" "$key" "$QWEN_CARD"
  LOAD_FIRST=""
  qwen_suite qwen27b "$key"
  local loads="Loads" k
  for k in ${(k)RES_STATUS}; do [[ $k == qwen27b:* && ${RES_STATUS[$k]} == SWAPS ]] && loads="Swaps"; done
  [[ ${RES_STATUS[qwen27b:Transcript A]} == "WON'T LOAD" || ${RES_STATUS[qwen27b:Roman 10]} == "WON'T LOAD" ]] && loads="Won't load"
  local t=$'\t'
  SHEET_LINES+=("New Tests  AA-AD (loads?, peak memory, prefill A/B/C, tok/s):${t}${loads}${t}$(agg_peak RES_PMEM qwen27b) GB${t}$(prefill_cell qwen27b)${t}$(cell "qwen27b:Roman 10" RES_TPS)")
  SHEET_LINES+=("New Tests  AS (model load time):${t}$(fmt $LOAD_FIRST)s")
  power_line qwen27b
}

test_ladder() {
  say ""; say "=== BONUS: AI ladder - Qwen3.8 27B at 4 / 5 / 6 / 8-bit (Roman 10) ==="
  # Dec 1: old ladder files where nothing ran kept re-uploading and overwriting the sheet. Rename them so uploads skip them.
  local jf; for jf in "$RESULTS_DIR"/*ladder*.txt(N); do
    grep -q "AU (AI ladder tok/s):" "$jf" || continue
    grep "AU (AI ladder tok/s):" "$jf" | grep -q "not downloaded" || { grep "AU (AI ladder tok/s):" "$jf" | grep -qE "[0-9]+\.[0-9]+" && continue; }
    mv "$jf" "$jf.skipped" 2>/dev/null; mv "${jf%.txt}.csv" "${jf%.txt}.csv.skipped" 2>/dev/null
  done
  # Dec 1 9:50 AM (LM Studio 0.4.28, M6 32GB): the four builds only show up through LM Studio's hub entry
  # ~/.lmstudio/hub/models/qwen/qwen3.8-27b/model.yaml, as ONE model "qwen/qwen3.8-27b". It loads the first build
  # listed under "base:" that is on the Mac, and refuses every per-build name. So for each rung: leave only that
  # build under "base:", restart LM Studio, check it now says that build, load "qwen/qwen3.8-27b". The original
  # file is put back at the end. Macs without the hub entry use the per-build names as before.
  local HUBY=$HOME/.lmstudio/hub/models/qwen/qwen3.8-27b/model.yaml
  [[ ! -f $HUBY && -f $HOME/.lmstudio/parked-hub/hub/models/qwen/qwen3.8-27b/model.yaml ]] && \
    { zsh "$SCRIPT_DIR/att-models.zsh" unpark-hub 2>&1 | tee -a "$REPORT"; ensure_server; }
  local HUBMODE=0; [[ -f $HUBY ]] && HUBMODE=1
  # Dec 1 10:40 AM: builds are found by name anywhere under ~/.lmstudio/models (any publisher folder, any
  # capitalization), not one fixed path: the 5-bit was skipped because its folder wasn't where the script looked.
  find_build() { # $1 bits, $2 root -> that build's folder
    local d n; for d in $2/*/*(N/); do n=${d:t:l}
      [[ $n == *27b* && $n == *mlx* && $n == *-${1}bit* ]] && { print -r -- $d; return 0; }; done; return 1; }
  unpark_builds() { local x d rel
    for x in 4 5 6 8; do d=$(find_build $x $HOME/.lmstudio/parked-models) || continue
      rel=${d#$HOME/.lmstudio/parked-models/}; [[ -e $HOME/.lmstudio/models/$rel ]] && continue
      mkdir -p "$HOME/.lmstudio/models/${rel:h}"; mv "$d" "$HOME/.lmstudio/models/$rel"; done; }
  unpark_builds   # builds left aside by an interrupted run go back first
  { local _x _d; say "  27B builds on this Mac:"; for _x in 4 5 6 8; do _d=$(find_build $_x $HOME/.lmstudio/models) && say "    ${_x}-bit: ${_d#$HOME/.lmstudio/models/}" || say "    ${_x}-bit: NOT FOUND under ~/.lmstudio/models"; done; }
  [[ -f $HUBY.att-orig ]] && { chmod 644 "$HUBY" 2>/dev/null; mv -f "$HUBY.att-orig" "$HUBY"; }   # undo the 10:15 AM yaml edit if a run left it
  # Dec 1 2:45 PM: every LM Studio trick (hub edits, parking, clones) still served the 4-bit for 5/6/8-bit on the 32GB.
  # So the ladder now skips LM Studio and runs each build's own folder with mlx-lm (the same MLX engine LM Studio
  # uses for these builds). No grouping, no guessing which build loaded. LADDER_ENGINE=lmstudio = the old way.
  if [[ ${LADDER_ENGINE:-mlx} == mlx ]]; then ladder_mlx; return 0; fi
  if (( ! HUBMODE )) && [[ -z $(models_json | jq -r '[.models[]? | select((.key // "") | test("27b"; "i"))] | .[0].key // empty' 2>/dev/null) ]]; then
    say "  !! LM Studio doesn't list the 27B at all on this Mac (no hub entry). Fix: LM Studio > Discover > search"
    say "     Qwen3.8 27B > the MLX 4-bit > Download (it finds the files already here), then run this again. Nothing logged."
    return 0
  fi
  lms_restart() {
    "$LMS" server stop >/dev/null 2>&1; osascript -e 'quit app "LM Studio"' >/dev/null 2>&1
    local i; for i in {1..30}; do pgrep -xq "LM Studio" || break; sleep 1; done
    open -ga "LM Studio"; sleep 12; ensure_server
  }
  pick_build() { # $1 bits -> prints a key that loads THAT build, or returns 1
    # Dec 1 3:10 PM: LM Studio reads the bit count off the END of a folder name ("...-5bit") and files every
    # folder that differs only by that suffix under ONE entry. That's what grouped the four 27B builds, and what
    # swallowed the "qwen27b-ladder-5bit" copy at 11:34. So each rung's copy gets a name with NO bit suffix
    # ("qwen27b-ladder-five"): its own entry, its own key. APFS clone: instant, no extra disk space.
    local src dst k i q w CL=$HOME/.lmstudio/models/att-ladder
    case $1 in 4) w=four;; 5) w=five;; 6) w=six;; 8) w=eight;; *) w=b$1;; esac
    src=$(find_build $1 $HOME/.lmstudio/models) || { say "  !! the ${1}-bit build isn't on this Mac" >&2; return 1; }
    dst=$CL/qwen27b-ladder-$w
    rm -rf $CL/*(N/) $HOME/.lmstudio/models/qwen27b-ladder-*(N/)   # one copy at a time; clear older runs' copies
    mkdir -p "$CL"
    cp -cR "$src" "$dst" 2>/dev/null || { rm -rf "$dst"; say "  !! couldn't make a clone of the ${1}-bit build (not APFS?)" >&2; return 1; }
    say "  ${1}-bit: made a separate copy named ${dst#$HOME/.lmstudio/models/} (no bit suffix, so LM Studio can't group it), restarting LM Studio..." >&2
    lms_restart >&2
    for i in {1..30}; do
      "$LMS" ls >/dev/null 2>&1   # nudges LM Studio to rescan
      k=$(models_json | jq -r --arg w "qwen27b-ladder-$w" '[.models[]? | select((.key // "") | ascii_downcase | endswith($w))][0].key // empty' 2>/dev/null)
      [[ -n $k ]] && break; sleep 4
    done
    [[ -z $k ]] && { say "  !! LM Studio didn't list the ${1}-bit copy" >&2; { models_json | jq -c '[.models[]? | {key, q: .quantization.name}]' | head -c 2000; print; } >> "$REPORT"; return 1; }
    q=$(models_json | jq -r --arg k "$k" '[.models[]? | select(.key==$k)][0].quantization.name // ""' 2>/dev/null)
    if [[ -n $q && $q != *"${1}"* ]]; then say "  !! the copy reports \"$q\", not ${1}-bit: not running it" >&2; return 1; fi
    say "  ${1}-bit: LM Studio lists it as $k (${q:-?}). Running it." >&2
    print -r -- "$k"
  }

  local b key parts=() reason
  for b in $LADDER_BITS; do
    local k="ladder:${b}-bit"
    if [[ $b == 4 && ${RES_STATUS[qwen27b:Roman 10]} == OK ]] && (( ! HUBMODE )); then
      say ""; say "  > 4-bit: already measured in Test 3 ($(fmt ${RES_TPS[qwen27b:Roman 10]}) tok/s), reusing it."
      RES_STATUS[$k]=OK; RES_TPS[$k]=${RES_TPS[qwen27b:Roman 10]}
    else
      if (( HUBMODE )); then key=$(pick_build $b) || key=""
        # Dec 1 10:45 AM: NO fallback here. A name-based load can quietly serve the 4-bit under a 5-bit label.
        # pick_build only says yes when the other three builds are moved out and LM Studio can open this one.
      else key=$(resolve_variant "${(P)${:-LADDER_${b}_MODEL}}" "qwen3\\.8-27b" $b); fi
      if [[ -z $key ]]; then
        say ""; say "  > ${b}-bit: LM Studio wouldn't switch to it, skipping. Photo this window for Claude."
        parts+=("${b}-bit: RERUN (LM Studio didn't switch)"); continue
      fi
      local mm=$(model_meta "$key") ob=0 xb; for xb in 4 5 6 8; do [[ $xb == $b ]] && continue; [[ $mm == *"| ${xb}bit |"* ]] && ob=1; done
      if (( ob )); then say ""; say "  > ${b}-bit: LM Studio would load a ${mm} build instead. Not running it (no fake number)."; parts+=("${b}-bit: RERUN (LM Studio didn't switch)"); continue; fi
      say "  ${b}-bit: using $key | $mm"
      reason="off"; reasoning_off_ok "$key" || reason=""
      run_prompt ladder "${b}-bit" "$key" $QWEN_CTX_AB /dev/null "$ROMAN10" "$reason" $QWEN_MAX
    fi
    parts+=("${b}-bit: $(cell $k RES_TPS)")
  done
  if (( HUBMODE )); then unpark_builds; rm -rf "$HOME/.lmstudio/models/att-ladder" $HOME/.lmstudio/models/qwen27b-ladder-*(N/); say "  Removed the ladder copies (they were clones: no disk space used). Restarting LM Studio..."; lms_restart; fi
  local t=$'\t'
  # Nov 30: the 32GB mini logged "not downloaded" for every rung. Nothing ran = nothing logged.
  # Nov 30 9:25 PM: every rung "Won't load" in 0 min on the 32GB = the key was wrong, not the Mac. Don't log that either.
  local nwl=0 nnd=0 pp; for pp in "${parts[@]}"; do [[ $pp == *"t load"* ]] && (( nwl++ )); [[ $pp == *"not downloaded"* || $pp == *"didn't switch"* ]] && (( nnd++ )); done
  if (( ${#parts} > 0 && nwl == ${#parts} )); then
    warn "AI ladder: every rung refused to load, even 4-bit (the 32GB loads the 27B fine elsewhere). Script problem, not logged. Photo the load errors above for Claude."
  elif (( ${#parts} > 0 && nnd == ${#parts} )); then
    warn "AI ladder: none of the 27B models are on this Mac or a plugged-in drive (AI Tests/LM Studio Models). Nothing logged."
  else
    SHEET_LINES+=("New Tests  AU (AI ladder tok/s):${t}${(j: | :)parts}")
  fi
}

# ---------- AI ladder on MLX directly (Dec 1 2:45 PM) ----------
mlx_python() { # prints a python whose mlx-lm can run Qwen3.8 (model type qwen3_5); sets it up once
  # Dec 1 3:30 PM: the 3:20 run got mlx-lm 0.29.1 ("Model type qwen3_5 not supported"): macOS's own Python is
  # too old for the newer mlx-lm, so pip quietly fell back. Order of preference:
  #   1) LM Studio's own MLX engine Python (it already runs the 4-bit 27B, so it supports it: same engine as LM Studio)
  #   2) our venv, if its mlx-lm supports qwen3_5
  #   3) rebuild our venv on Python 3.12 via uv (downloads Python + mlx-lm once, needs internet)
  local OK='import mlx_lm, mlx_lm.models.qwen3_5' V=$HOME/.att/mlx-venv py UV
  for py in $HOME/.lmstudio/extensions/backends/*mlx*/**/bin/python3(N-.On) $HOME/.lmstudio/extensions/backends/*mlx*/**/python3(N-.On); do
    "$py" -c "$OK" 2>/dev/null && { print -r -- "$py"; return 0; }
  done
  [[ -x $V/bin/python ]] && "$V/bin/python" -c "$OK" 2>/dev/null && { print -r -- "$V/bin/python"; return 0; }
  print -r -- "  Setting up the MLX test tool with a newer Python, one time only (2-3 min)..." >&2
  UV=$(command -v uv 2>/dev/null); [[ -z $UV && -x $HOME/.local/bin/uv ]] && UV=$HOME/.local/bin/uv
  if [[ -z $UV ]]; then curl -LsSf https://astral.sh/uv/install.sh | sh >&2 2>&1; UV=$HOME/.local/bin/uv; fi
  [[ -x $UV ]] || return 1
  mkdir -p "$HOME/.att"; rm -rf "$V"
  "$UV" venv --python 3.12 "$V" >&2 || return 1
  "$UV" pip install --python "$V/bin/python" -q "mlx-lm>=0.31.1" >&2 || return 1
  "$V/bin/python" -c "$OK" 2>/dev/null || return 1
  print -r -- "  MLX test tool ready." >&2
  print -r -- "$V/bin/python"
}

write_ladder_runner() {
  cat > "$TMP/ladder_run.py" <<'EOF'
import sys, json, time
from mlx_lm import load, stream_generate
path, prompt, maxtok = sys.argv[1], sys.argv[2], int(sys.argv[3])
def chat(tok, text):
    m = [{"role": "user", "content": text}]
    try:
        return tok.apply_chat_template(m, add_generation_prompt=True, tokenize=False, enable_thinking=False)
    except TypeError:
        return tok.apply_chat_template(m, add_generation_prompt=True, tokenize=False)
t0 = time.time()
model, tok = load(path)
load_s = time.time() - t0
print("LOADED %.1fs" % load_s, file=sys.stderr, flush=True)
for _ in stream_generate(model, tok, chat(tok, "Reply with the word OK."), max_tokens=8):
    pass
print("WARM", file=sys.stderr, flush=True)
t1 = time.time(); ttft = None; last = None; n = 0
for r in stream_generate(model, tok, chat(tok, prompt), max_tokens=maxtok):
    if ttft is None: ttft = time.time() - t1
    last = r; n += 1
    if n % 50 == 0: print("%d tokens" % n, file=sys.stderr, flush=True)
g = lambda a: getattr(last, a, None)
print(json.dumps({"gen_tps": g("generation_tps"), "prompt_tps": g("prompt_tps"), "out": g("generation_tokens"),
                  "in": g("prompt_tokens"), "ttft": ttft, "load_s": load_s, "peak_gb": g("peak_memory"),
                  "finish": g("finish_reason")}))
EOF
}

# ladder_mlx_prompt <python> <result key> <label> <model folder>: RUNS fresh loads, median kept, same rules as LM Studio runs
ladder_mlx_prompt() {
  local PY=$1 k=$2 label=$3 dir=$4 i st="" first_load="" lim=$(( LOAD_TIMEOUT + GEN_TIMEOUT ))
  local tpss=() ttfts=() outs=() ins=() mems=() swaps=() watts=()
  local out=$TMP/mlx_out.json errf=$TMP/mlx_err.txt base_swap pid t0 el=0 ph rc PK
  say ""; say "  > $label   ($RUNS runs, fresh load each run)   ${dir#$HOME/.lmstudio/models/}"
  for (( i = 1; i <= RUNS; i++ )); do
    PK=""; el=0
    rm -f "$out" "$errf"; : > "$errf"; base_swap=$(swap_used); BASE_MEM=$(mem_used)
    start_sampler; start_power
    "$PY" -u "$TMP/ladder_run.py" "$dir" "$ROMAN10" $QWEN_MAX > "$out" 2> "$errf" &
    pid=$!; t0=$EPOCHSECONDS
    while kill -0 $pid 2>/dev/null; do
      el=$(( EPOCHSECONDS - t0 ))
      if grep -q '^WARM' "$errf"; then ph="writing $(grep -E '^[0-9]+ tokens' "$errf" | tail -1)"
      elif grep -q '^LOADED' "$errf"; then ph="warming up"; else ph="loading the model"; fi
      printf "\r      run %d: %-28s %d:%02d   swap %s GB   " $i "$ph" $(( el / 60 )) $(( el % 60 )) "$(swap_used)"
      if (( el > lim )); then kill $pid 2>/dev/null; sleep 2; kill -9 $pid 2>/dev/null; break; fi
      sleep 2
    done
    wait $pid 2>/dev/null; rc=$?
    printf "\r%90s\r" ""
    stop_power; stop_sampler
    R_TPS=""; R_TTFT=""; R_OUT=""; R_IN=""; LOAD_S=""; RUN_NOTE=""
    if [[ -s $out ]] && jq -e '.gen_tps' "$out" >/dev/null 2>&1; then
      read R_TPS R_TTFT R_OUT R_IN LOAD_S PK < <(jq -r '[.gen_tps,.ttft,.out,.in,.load_s,.peak_gb] | map(tostring) | join(" ")' "$out")
      RUN_ST=OK
      [[ $(jq -r '.finish // ""' "$out") == length ]] && RUN_NOTE="hit ${QWEN_MAX}-token cap"
    elif grep -q '^LOADED' "$errf"; then
      RUN_ST=SWAPS; (( el > lim )) && RUN_NOTE="still going after ${lim}s, stopped" || RUN_NOTE="stopped mid-run (exit $rc): $(tail -1 "$errf" | cut -c1-140)"
    else
      RUN_ST="WON'T LOAD"; RUN_NOTE="didn't load (exit $rc): $(grep -v '^ *$' "$errf" | tail -2 | tr '\n' ' ' | cut -c1-160)"
    fi
    SWAP_ADD=$(awk -v a=$PEAK_SWAP -v b=$base_swap 'BEGIN{d=a-b; if(d<0)d=0; printf "%.2f", d}')
    if [[ $RUN_ST == OK ]] && { awk -v d=$SWAP_ADD -v f=$SWAP_FLAG_GB 'BEGIN{exit !(d>f)}' || (( PEAK_PRESS >= 4 )); }; then
      RUN_ST=SWAPS; RUN_NOTE="${RUN_NOTE:+$RUN_NOTE; }finished but swapped ${SWAP_ADD} GB"
    fi
    (( i == 1 )) && first_load=$LOAD_S
    say "      run $i: $RUN_ST  TTFT $(fmt $R_TTFT)s  $(fmt $R_TPS) tok/s  ${R_OUT:--} tokens  load $(fmt $LOAD_S)s  peak ${PEAK_MEM} GB (MLX says $(fmt $PK))  swap +${SWAP_ADD} GB${AVG_W:+  ${AVG_W} W}"
    [[ -n $RUN_NOTE ]] && say "             $RUN_NOTE"
    print -r -- "$LABEL,$CHIP,$RAM_GB,ladder,\"mlx:${dir:t}\",$label,$QWEN_CTX_AB,$i,$RUN_ST,$R_TTFT,$R_TPS,$R_IN,$R_OUT,,$LOAD_S,$BASE_MEM,$PEAK_MEM,$SWAP_ADD,$(pressure_name $PEAK_PRESS),$AVG_W,$THERM,\"engine mlx-lm ${MLXV}; ${RUN_NOTE//\"/}\"" | tee -a "$CSV" >> "$ALL_CSV"
    mems+=($PEAK_MEM); swaps+=($SWAP_ADD)
    case $RUN_ST in
      "WON'T LOAD") st="WON'T LOAD"; break ;;
      SWAPS)        st=SWAPS ;;
      OK)           [[ -z $st ]] && st=OK ;;
    esac
    [[ -n $R_TPS ]] && tpss+=($R_TPS); [[ -n $R_TTFT ]] && ttfts+=($R_TTFT)
    [[ -n $R_OUT ]] && outs+=($R_OUT); [[ -n $R_IN ]] && ins+=($R_IN); [[ -n $AVG_W ]] && watts+=($AVG_W)
    [[ $RUN_ST == SWAPS && -z $R_TPS ]] && { say "      (stopping repeats: this one is swapping too hard)"; break; }
    (( i < RUNS )) && { say "      cooling down ${COOLDOWN}s..."; sleep $COOLDOWN; }
  done
  RES_STATUS[$k]=$st; RES_TPS[$k]=$(median $tpss); RES_TTFT[$k]=$(median $ttfts)
  local mo=$(median $outs) mi=$(median $ins); RES_OUT[$k]=${mo%.*}; RES_IN[$k]=${mi%.*}
  RES_PMEM[$k]=$(maxof $mems); RES_SWAP[$k]=$(maxof $swaps); RES_LOAD[$k]=$first_load
  local mw=$(median $watts); [[ -n $mw ]] && RES_W[$k]=$(printf "%.1f" $mw)
  say "      MEDIAN: $st  $(fmt ${RES_TPS[$k]}) tok/s  peak ${RES_PMEM[$k]:--} GB  swap +${RES_SWAP[$k]:--} GB"
  [[ $st != "WON'T LOAD" ]] && { say "      cooling down ${COOLDOWN}s..."; sleep $COOLDOWN; }
  return 0
}

ladder_mlx() {
  say "  Engine: MLX directly (mlx-lm), loading each build's own folder."
  say "  (LM Studio groups the four 27B builds as one model and kept serving the 4-bit, so it's skipped here.)"
  rm -rf "$HOME/.lmstudio/models/att-ladder" 2>/dev/null
  "$LMS" unload --all >/dev/null 2>&1
  local PY; PY=$(mlx_python) || { warn "AI ladder: couldn't set up mlx-lm (it needs internet the first time). Nothing logged. Photo this window for Claude."; return 0; }
  MLXV=$("$PY" -c 'import importlib.metadata as m; print(m.version("mlx-lm"))' 2>/dev/null)
  say "  mlx-lm ${MLXV:-?}, ${RUNS} runs per build, Roman 10 prompt, thinking off, greedy (temp 0), max ${QWEN_MAX} tokens"
  write_ladder_runner
  local b dir parts=() wall="" k sub
  for b in $LADDER_BITS; do
    k="ladder:${b}-bit"
    if [[ -n $wall ]]; then
      say ""; say "  > ${b}-bit: skipped, the ${wall}-bit already didn't load (this one is bigger)"
      RES_STATUS[$k]="WON'T LOAD"; parts+=("${b}-bit: Won't load"); continue
    fi
    dir=$(find_build $b $HOME/.lmstudio/models) || { say ""; say "  > ${b}-bit: not on this Mac, skipping"; parts+=("${b}-bit: not downloaded"); continue; }
    [[ -f $dir/config.json ]] || { sub=$(print -l $dir/**/config.json(N) | head -1); [[ -n $sub ]] && dir=${sub:h}; }
    ladder_mlx_prompt "$PY" "$k" "${b}-bit" "$dir"
    [[ ${RES_STATUS[$k]} == "WON'T LOAD" ]] && wall=$b
    parts+=("${b}-bit: $(cell $k RES_TPS)")
  done
  local t=$'\t' nwl=0 nnd=0 pp
  for pp in "${parts[@]}"; do [[ $pp == *"t load"* ]] && (( nwl++ )); [[ $pp == *"not downloaded"* ]] && (( nnd++ )); done
  if (( ${#parts} > 0 && nwl == ${#parts} )); then
    warn "AI ladder: every rung refused to load, even 4-bit. Not logged. Photo the errors above for Claude."
  elif (( ${#parts} > 0 && nnd == ${#parts} )); then
    warn "AI ladder: none of the 27B builds are on this Mac. Nothing logged."
  else
    SHEET_LINES+=("New Tests  AU (AI ladder tok/s):${t}${(j: | :)parts} (MLX direct, mlx-lm ${MLXV:-?})")
  fi
}

test_moe() {
  say ""; say "=== TEST 4: MoE model (30B-class, ~3B active) ==="
  local key=$(resolve_model "$MOE_MODEL" "$MOE_PATTERN")
  [[ -z $key ]] && { warn "No 30B-A3B MoE model downloaded (set MOE_MODEL= to its key). Skipping."; return; }
  test_card "MoE" "$key" "$QWEN_CARD"
  qwen_suite moe "$key"
  local t=$'\t' loads="Loads" k
  for k in ${(k)RES_STATUS}; do [[ $k == moe:* && ${RES_STATUS[$k]} == SWAPS ]] && loads="Swaps"; done
  [[ ${RES_STATUS[moe:Transcript A]} == "WON'T LOAD" || ${RES_STATUS[moe:Roman 10]} == "WON'T LOAD" ]] && loads="Won't load"
  SHEET_LINES+=("New Tests  BB-BE (MoE loads?, peak memory, prefill A/B/C, tok/s):${t}${loads}${t}$(agg_peak RES_PMEM moe) GB${t}$(prefill_cell moe)${t}$(cell "moe:Roman 10" RES_TPS)")
  power_line moe
}

test_coding() {
  say ""; say "=== TEST 5: Coding task (time to finish) ==="
  local keys=() names=() key
  key=$(resolve_model "${CODE_MODEL:-$QWEN9_MODEL}" "$QWEN9_PATTERN"); [[ -z $key ]] && key=$(resolve_model "" "$QWEN9_LOOSE")
  [[ -n $key ]] && { keys+=($key); names+=("9B"); }
  key=$(resolve_model "$MOE_MODEL" "$MOE_PATTERN"); [[ -n $key ]] && { keys+=($key); names+=("MoE"); }
  (( ${#keys} )) || { warn "Need Qwen 3.5 9B or a MoE model for the coding test. Skipping."; return; }
  local i reason
  for (( i = 1; i <= ${#keys}; i++ )); do
    test_card "Coding task (${names[$i]})" "${keys[$i]}" "Thinking OFF, context 8K, max $CODE_MAX tokens. Prompt: \"$CODE_PROMPT\""
    reason="off"; reasoning_off_ok "${keys[$i]}" || reason=""
    run_prompt coding "${names[$i]}" "${keys[$i]}" $QWEN_CTX_AB /dev/null "$CODE_PROMPT" "$reason" $CODE_MAX
  done
  local t=$'\t' c9="-" cm="-"
  [[ -n ${RES_STATUS[coding:9B]} ]] && c9="$(fmt ${RES_TOTAL[coding:9B]})s / $(cell coding:9B RES_TPS)"
  [[ -n ${RES_STATUS[coding:MoE]} ]] && cm="$(fmt ${RES_TOTAL[coding:MoE]})s / $(cell coding:MoE RES_TPS)"
  SHEET_LINES+=("New Tests  BF-BG (coding 9B, coding MoE: time to finish / tok/s):${t}${c9}${t}${cm}")
  power_line coding
}

test_agents() {
  say ""; say "=== TEST 6: Several agents at once (1 request vs $AGENTS at the same time) ==="
  local key=$(resolve_model "$QWEN9_MODEL" "$QWEN9_PATTERN"); [[ -z $key ]] && key=$(resolve_model "" "$QWEN9_LOOSE")
  [[ -z $key ]] && { warn "Qwen 3.5 9B isn't in LM Studio's model list. Skipping (see the model check at the top)."; return; }
  test_card "Agents" "$key" "Thinking OFF, context 8K. Same Roman 10 prompt sent once, then $AGENTS copies at the same time. Total tok/s = all tokens / wall time."
  local reason="off"; reasoning_off_ok "$key" || reason=""
  run_prompt agents "1 at a time" "$key" $QWEN_CTX_AB /dev/null "$ROMAN10" "$reason" $QWEN_MAX
  (( $? == 2 )) && return
  local single=${RES_TPS[agents:1 at a time]} r aggs=() pers=() mems=() t0 a pids tot tps_list n wall agg per
  say ""; say "  > $AGENTS at the same time   ($RUNS runs)"
  for (( r = 1; r <= RUNS; r++ )); do
    start_sampler
    if ! load_model "$key" $QWEN_CTX_AB; then stop_sampler; warn "Load failed: $LOAD_ERR"; return; fi
    make_payload "$TMP/warm.json" "$INSTANCE" /dev/null "Reply with the word OK." "$reason" 8
    chat "$TMP/warm.json" $WARM_TIMEOUT quiet
    make_payload "$TMP/agent.json" "$INSTANCE" /dev/null "$ROMAN10" "$reason" $QWEN_MAX
    start_power
    t0=$EPOCHREALTIME; pids=()
    for (( a = 1; a <= AGENTS; a++ )); do
      curl -s -m $GEN_TIMEOUT "${AUTH[@]}" -H 'Content-Type: application/json' -d @"$TMP/agent.json" "$(endpoint_for "$TMP/agent.json")" -o "$TMP/agent$a.json" &
      pids+=($!)
    done
    wait $pids
    wall=$(( EPOCHREALTIME - t0 ))
    stop_power; stop_sampler
    "$LMS" unload --all >/dev/null 2>&1
    tot=0; tps_list=()
    for (( a = 1; a <= AGENTS; a++ )); do
      n=$(jq -r '.stats.total_output_tokens // .usage.completion_tokens // 0' "$TMP/agent$a.json" 2>/dev/null); tot=$(( tot + ${n:-0} ))
      tps_list+=($(jq -r '.stats.tokens_per_second // empty' "$TMP/agent$a.json" 2>/dev/null))
    done
    agg=$(awk -v t=$tot -v w=$wall 'BEGIN{printf "%.2f", t/w}'); per=$(median $tps_list)
    aggs+=($agg); [[ -n $per ]] && pers+=($per); mems+=($PEAK_MEM)
    say "      run $r: ${tot} tokens in $(printf %.1f $wall)s = ${agg} tok/s total, $(fmt $per) tok/s each  peak ${PEAK_MEM} GB${AVG_W:+  ${AVG_W} W}"
    print -r -- "$LABEL,$CHIP,$RAM_GB,agents,\"$key\",$AGENTS at once,$QWEN_CTX_AB,$r,OK,,$agg,,$tot,$wall,,,$PEAK_MEM,,,$AVG_W,$THERM,\"total tok/s; each $per\"" | tee -a "$CSV" >> "$ALL_CSV"
    (( r < RUNS )) && sleep $COOLDOWN
  done
  local m_agg=$(median $aggs) m_per=$(median $pers)
  say "      MEDIAN: $(fmt $m_agg) tok/s total with $AGENTS at once vs $(fmt $single) with 1 ($(awk -v a=$m_agg -v s=$single 'BEGIN{ if(s>0) printf "%.1fx", a/s }'))"
  local t=$'\t'
  SHEET_LINES+=("New Tests  BH-BI (agents: 1 request tok/s, $AGENTS at once total tok/s):${t}$(fmt $single)${t}$(fmt $m_agg)")
  EXTRA_LINES+=("Agents: $AGENTS at once = $(fmt $m_per) tok/s each, peak $(maxof $mems) GB")
  sleep $COOLDOWN
}

find_dir() { # $1 = folder name. Prints full path.
  local d f
  for d in "$SCRIPT_DIR" "$PROMPT_DIR" "$HOME/Desktop" "$HOME/Downloads" /Volumes/*(N); do
    [[ $d == "/Volumes/Macintosh HD"* ]] && continue
    f=$(find "$d" -maxdepth 3 -type d -name "$1" 2>/dev/null | head -1)
    [[ -n $f ]] && { print -r -- "$f"; return 0; }
  done
  return 1
}

# One whisper.cpp mode, RUNS times. $1 label  $2 binary  $3 model  $4 audio  $5 audio seconds  $6 key
whisper_mode() {
  local label=$1 bin=$2 model=$3 audio=$4 dur=$5 k="whisper:$6" r secs=() ws=() anes=() t0 rc wall rt
  say ""; say "  > $label   ($RUNS runs)"
  if [[ $6 == coreml ]]; then
    say "      warm-up (not timed): first Core ML run on a Mac compiles the model for the Neural Engine..."
    "$bin" -m "$model" -f "$WHISPER_DIR/samples/jfk.wav" -nt >/dev/null 2>"$TMP/whisper.log"
    if ! grep -q "Core ML model loaded" "$TMP/whisper.log"; then
      warn "Core ML model did NOT load, so this wouldn't be a Neural Engine run. Skipping. ($(grep -i coreml "$TMP/whisper.log" | tail -1))"
      RES_STATUS[$k]=ERROR; return
    fi
  fi
  for (( r = 1; r <= RUNS; r++ )); do
    start_sampler; start_power
    t0=$EPOCHREALTIME
    "$bin" -m "$model" -f "$audio" -t $WHISPER_THREADS -otxt -of "$TMP/whisper" >/dev/null 2>"$TMP/whisper.log"
    rc=$?; wall=$(( EPOCHREALTIME - t0 ))
    stop_power; stop_sampler
    if (( rc != 0 )); then warn "whisper.cpp failed: $(grep -iE 'error|fail|invalid|unable|not found' "$TMP/whisper.log" | grep -v '^ *[0-9]' | head -3)"; RES_STATUS[$k]=ERROR; return; fi
    secs+=($wall); [[ -n $AVG_W ]] && ws+=($AVG_W); [[ -n $ANE_W ]] && anes+=($ANE_W)
    rt=""; [[ -n $dur ]] && rt=$(awk -v d=$dur -v w=$wall 'BEGIN{printf "%.1fx realtime", d/w}')
    say "      run $r: $(printf %.1f $wall)s  $rt  peak ${PEAK_MEM} GB${AVG_W:+  ${AVG_W} W}${ANE_W:+  (Neural Engine ${ANE_W} W)}"
    print -r -- "$LABEL,$CHIP,$RAM_GB,whisper,\"${model:t}\",$label,,$r,OK,,,,,$wall,,,$PEAK_MEM,,,$AVG_W,$THERM,\"$rt; ANE ${ANE_W:-?} W\"" | tee -a "$CSV" >> "$ALL_CSV"
    # Nov 29: the 24/256 mini spent 15 min on three CPU-fallback runs (305 s each vs 17 s). Catch it on run 1:
    # clear macOS's compiled Neural Engine model cache and try once more; if it's still on the CPU, stop.
    if [[ $6 == coreml && -n ${RES_TOTAL[whisper:metal]} ]] && (( r == 1 )) && awk -v c=$wall -v g=${RES_TOTAL[whisper:metal]} 'BEGIN{exit !(c > 3*g)}'; then
      if [[ -z $WHISPER_RETRIED ]]; then
        WHISPER_RETRIED=1
        warn "Run 1 took $(printf %.0f $wall) s vs $(printf %.0f ${RES_TOTAL[whisper:metal]}) s on the GPU: Core ML fell back to the CPU. Clearing the Neural Engine model cache and trying once more..."
        local cdir=$(getconf DARWIN_USER_CACHE_DIR 2>/dev/null)
        [[ -n $cdir && -d $cdir ]] && rm -rf "${cdir}"com.apple.e5rt.e5bundlecache "${cdir}"whisper-cli-coreml 2>/dev/null
        sleep $COOLDOWN; whisper_mode "$@"; return
      fi
      warn "Still on the CPU after clearing the cache: stopping after run 1. Restart this Mac (and free space if it's low), then rerun whisper."
      RES_STATUS[$k]="NOT ANE"; RES_TOTAL[$k]=$wall; return
    fi
    (( r < RUNS )) && sleep $COOLDOWN
  done
  local m=$(median $secs) mw=$(median $ws) ma=$(median $anes)
  [[ -n $mw ]] && mw=$(printf "%.1f" $mw); [[ -n $ma ]] && ma=$(printf "%.2f" $ma)
  rt=""; [[ -n $dur ]] && rt=$(awk -v d=$dur -v w=$m 'BEGIN{printf "%.1fx", d/w}')
  RES_STATUS[$k]=OK; RES_TOTAL[$k]=$m; RES_W[$k]=$mw; RES_TPS[$k]=$rt; RES_IN[$k]=$ma
  # Nov 22: the kit's Core ML build is locked to CPU + Neural Engine (MLComputeUnitsCPUAndNeuralEngine), so it can't
  # use the GPU. A 0 W Neural Engine reading is powermetrics not reporting it, not a GPU run: note it, keep the result.
  if [[ $6 == coreml && -n $ma ]] && (( ma < 0.05 )); then
    if grep -q "CPUAndNeuralEngine" "$WHISPER_DIR/BUILD-INFO.txt" 2>/dev/null; then
      say "      (Neural Engine watts read 0: powermetrics isn't reporting it on this macOS. The build is locked to CPU + Neural Engine, so the time is valid.)"
      RES_IN[$k]="n/a"
    else
      warn "Neural Engine stayed at ~0 W and this kit was built before the Neural Engine lock (Nov 20 evening), so Core ML may have used the GPU."
      warn "Fix: on the Studio run  zsh whisper-coreml-setup.sh  (rebuilds the kit locked to the Neural Engine), copy whisper-test to the drives, rerun."
      RES_STATUS[$k]="NOT ANE"
    fi
  fi
  say "      MEDIAN: $(printf %.1f $m)s  ${rt:+$rt realtime}${mw:+  ${mw} W}${ma:+  (Neural Engine $ma W)}"
  sleep $COOLDOWN
}

test_whisper() {
  say ""; say "=== TEST 7: Whisper transcription - GPU (Metal) vs Neural Engine (Core ML) ==="
  WHISPER_DIR=$(find_dir whisper-test)
  # Nov 22: a kit locked to the Neural Engine on a drive replaces an older (unlocked) one on this Mac
  local locked v
  locked() { grep -q CPUAndNeuralEngine "$1/BUILD-INFO.txt" 2>/dev/null; }
  if [[ -n $WHISPER_DIR && $WHISPER_DIR != /Volumes/* ]] && ! locked "$WHISPER_DIR"; then
    for v in /Volumes/*/"Adam Talks Tech Tests"/"AI Tests"/whisper-test(N); do locked "$v" && { WHISPER_DIR=$v; rm -rf "$SCRIPT_DIR/whisper-test"; break; }; done
  fi
  # Nov 22: found on a drive -> copy it (and the audio) onto this Mac once, so next time no drive is needed
  if [[ $WHISPER_DIR == /Volumes/* && -x $WHISPER_DIR/bin/whisper-cli-metal ]]; then
    say "  Copying the Whisper kit from ${${WHISPER_DIR#/Volumes/}%%/*} onto this Mac (1.6 GB, once)..."
    ditto "$WHISPER_DIR" "$SCRIPT_DIR/whisper-test" && ditto "${WHISPER_DIR:h}/Whisper test audio.wav" "$SCRIPT_DIR/Whisper test audio.wav" 2>/dev/null && WHISPER_DIR="$SCRIPT_DIR/whisper-test"
  fi
  if [[ -z $WHISPER_DIR || ! -x $WHISPER_DIR/bin/whisper-cli-metal ]]; then
    warn "No Whisper kit on this Mac or a plugged-in drive. Plug in P7 or P9 (they have it) and rerun: it copies itself over. Skipping."; return
  fi
  # Nov 22 (Adam: anything run on the wrong Whisper kit gets rerun): never run on an old, unlocked kit.
  # First try to get the new kit (drive or download).
  if ! locked "$WHISPER_DIR" && [[ -f "${SCRIPT_DIR:h}/Tools/att-whisper-kit.zsh" ]]; then
    zsh "${SCRIPT_DIR:h}/Tools/att-whisper-kit.zsh" && WHISPER_DIR="$SCRIPT_DIR/whisper-test"
  fi
  if ! locked "$WHISPER_DIR"; then
    warn "Old Whisper kit (not locked to the Neural Engine) and no new kit on a plugged-in drive. Old Whisper kit: not run."
    warn "Plug in the P9, OWC Envoy or LaCie (they have the Nov 22 kit) and run Whisper again. Nothing gets logged from this."
    return
  fi
  xattr -dr com.apple.quarantine "$WHISPER_DIR" 2>/dev/null   # copied/AirDropped kits get blocked otherwise
  # Nov 22 evening: a garbled kit made both programs crash instantly (16", M5 Pro MBP). Quick 11 s check first;
  # a bad kit on this Mac is thrown out and fetched again (drive or download) before anything is timed.
  if [[ $WHISPER_DIR != /Volumes/* && ! -f $WHISPER_DIR/.selftest-ok ]] && ! "$WHISPER_DIR/bin/whisper-cli-metal" -m "$WHISPER_DIR/models/ggml-large-v3-turbo.bin" -f "$WHISPER_DIR/samples/jfk.wav" -nt 2>/dev/null | grep -qi "ask not"; then
    warn "The Whisper kit on this Mac fails its 11 s test (garbled download). Getting a fresh copy..."
    rm -rf "$WHISPER_DIR"
    zsh "${SCRIPT_DIR:h}/Tools/att-whisper-kit.zsh" && WHISPER_DIR="$SCRIPT_DIR/whisper-test" || { warn "Couldn't get a working Whisper kit. Not run, nothing logged."; return; }
  fi
  local model="$WHISPER_DIR/models/ggml-large-v3-turbo.bin" audio
  [[ -s $model ]] || { warn "Model missing in $WHISPER_DIR/models. Rerun whisper-coreml-setup.sh."; return; }
  audio=$(need_file "$WHISPER_AUDIO") || return
  local dur=$(afinfo "$audio" 2>/dev/null | awk '/estimated duration/{print $3; exit}')
  WHISPER_THREADS=$(sysctl -n hw.perflevel0.physicalcpu 2>/dev/null); [[ -z $WHISPER_THREADS ]] && WHISPER_THREADS=4
  test_card "Whisper" "" "$(head -1 "$WHISPER_DIR/BUILD-INFO.txt" 2>/dev/null), large-v3-turbo, audio ${audio:t} ($(printf %.0f ${dur:-0})s), $WHISPER_THREADS threads, median of $RUNS. Same code, two builds: GPU (Metal) and Core ML (encoder on the Neural Engine)."
  "$LMS" unload --all >/dev/null 2>&1
  (( HAVE_SUDO && POWER == 1 )) || warn "No password given, so no watts. The Neural Engine watts are the proof it was used."
  whisper_mode "GPU (Metal)" "$WHISPER_DIR/bin/whisper-cli-metal" "$model" "$audio" "$dur" metal
  if [[ -x $WHISPER_DIR/bin/whisper-cli-coreml && -d ${model%.bin}-encoder.mlmodelc ]]; then
    whisper_mode "Neural Engine (Core ML)" "$WHISPER_DIR/bin/whisper-cli-coreml" "$model" "$audio" "$dur" coreml
  else
    warn "Core ML build or encoder missing in $WHISPER_DIR. Rerun whisper-coreml-setup.sh."
  fi
  # Nov 23: a Neural Engine run far slower than the GPU run means Core ML fell back to the CPU
  # (iMac 871 s and 24/256 mini 302 s vs ~17 s on the GPU, both low on free space). Held, not logged.
  if [[ ${RES_STATUS[whisper:coreml]} == OK && ${RES_STATUS[whisper:metal]} == OK ]] && \
     awk -v c=${RES_TOTAL[whisper:coreml]} -v g=${RES_TOTAL[whisper:metal]} 'BEGIN{exit !(c > 3*g)}'; then
    warn "Neural Engine run took $(printf %.0f ${RES_TOTAL[whisper:coreml]}) s vs $(printf %.0f ${RES_TOTAL[whisper:metal]}) s on the GPU: Core ML ran on the CPU, not the Neural Engine. Free space (Tools/att-space.zsh), restart, rerun."
    RES_STATUS[whisper:coreml]="NOT ANE"
  fi
  local t=$'\t' cm cc
  cm=$( [[ ${RES_STATUS[whisper:metal]} == OK ]] && print -n "$(printf %.1f ${RES_TOTAL[whisper:metal]})s / ${RES_TPS[whisper:metal]}" || print -n "-")
  cc=$( [[ ${RES_STATUS[whisper:coreml]} == OK ]] && print -n "$(printf %.1f ${RES_TOTAL[whisper:coreml]})s / ${RES_TPS[whisper:coreml]}$([[ ${RES_IN[whisper:coreml]} == n/a ]] || print -n " / ANE ${RES_IN[whisper:coreml]:-?} W")" || print -n "${RES_STATUS[whisper:coreml]:--} (don't log)")
  SHEET_LINES+=("New Tests  BJ-BK (Whisper GPU, Whisper Neural Engine):${t}${cm}${t}${cc}")
}

test_llamabench() {
  say ""; say "=== CHECK: llama-bench (standard llama.cpp pp512 / tg128) ==="
  command -v llama-bench >/dev/null || { warn "llama.cpp isn't installed. Run: brew install llama.cpp   Skipping."; return; }
  local gguf=${LLAMA_GGUF:-$(find "$HOME/.lmstudio/models" -maxdepth 4 -iname '*gemma-3-4b*q4_k_m*.gguf' 2>/dev/null | head -1)}
  [[ -z $gguf ]] && { warn "No Gemma 3 4B Q4_K_M GGUF in LM Studio's models folder (download that build, or set LLAMA_GGUF=). Skipping."; return; }
  "$LMS" unload --all >/dev/null 2>&1
  test_card "llama-bench" "" "llama.cpp $(brew list --versions llama.cpp 2>/dev/null), ${gguf:t}, -p 512 -n 128 -r $RUNS, all layers on GPU"
  start_power
  llama-bench -m "$gguf" -p 512 -n 128 -r $RUNS -ngl 99 -o json > "$TMP/lb.json" 2>"$TMP/lb.log"
  local rc=$?; stop_power
  (( rc == 0 )) || { warn "llama-bench failed: $(tail -2 "$TMP/lb.log")"; return; }
  local pp=$(jq -r '.[] | select(.n_prompt > 0 and .n_gen == 0) | .avg_ts' "$TMP/lb.json" | head -1)
  local tg=$(jq -r '.[] | select(.n_gen > 0 and .n_prompt == 0) | .avg_ts' "$TMP/lb.json" | head -1)
  local build=$(jq -r '.[0].build_commit // empty' "$TMP/lb.json")
  say "      pp512: $(fmt $pp) tok/s   tg128: $(fmt $tg) tok/s   (llama.cpp build ${build:-?})${AVG_W:+  ${AVG_W} W}"
  print -r -- "$LABEL,$CHIP,$RAM_GB,llamabench,\"${gguf:t}\",pp512/tg128,,,OK,,$tg,512,128,,,,,,,$AVG_W,$THERM,\"pp512 $pp\"" | tee -a "$CSV" >> "$ALL_CSV"
  SHEET_LINES+=("New Tests  BL (llama-bench pp512 / tg128):"$'\t'"$(fmt $pp) / $(fmt $tg)")
  EXTRA_LINES+=("llama-bench llama.cpp build: ${build:-?}")
}

# ---------- Main ----------
CMD=${1:-help}
case $CMD in
  info|gemma|qwen9b|qwen27b|ladder|moe|coding|agents|whisper|llamabench|core|all) ;;
  *) sed -n '2,35p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
esac
[[ $RUNS == <1-> ]] || { print "RUNS must be 1 or more"; exit 1; }

for tool in curl jq awk; do command -v $tool >/dev/null || die "$tool is missing"; done
gather_info
mkdir -p "$RESULTS_DIR" "$ALL_DIR" || die "Can't create $RESULTS_DIR"
STAMP=$(date +%Y-%m-%d_%H%M)
BASE="$RESULTS_DIR/${LABEL//\//-} - $CMD - $STAMP"
REPORT="$BASE.txt"; CSV="$BASE.csv"; ALL_CSV="$ALL_DIR/All Macs lmstudio.csv"
HEADER="mac,chip,ram_gb,test,model,prompt,context,run,status,ttft_s,tok_s,input_tokens,output_tokens,total_s,load_s,mem_before_gb,peak_mem_gb,swap_added_gb,peak_pressure,avg_watts,heat,notes"
: > "$REPORT"
print -r -- "$HEADER" > "$CSV"
[[ -s $ALL_CSV ]] || print -r -- "$HEADER" > "$ALL_CSV"

say "LM Studio test suite v2 - $CMD - $(date '+%b %d, %Y %I:%M %p')"
say "-----------------------------------------------------------------"
print_info

if [[ $CMD == info ]]; then
  ensure_server
  say ""; say "Test files:"
  for f in "$APPLE_FILE" "$TRANSCRIPT_A" "$TRANSCRIPT_B" "$TRANSCRIPT_C" "$WHISPER_AUDIO" "$WHISPER_MODEL"; do
    p=$(find_file "$f") && say "  ok       $p" || say "  MISSING  $f"
  done
  say ""; say "Tools:"
  command -v whisper-cli >/dev/null && say "  ok       whisper-cli" || say "  missing  whisper-cli (whisper test only: brew install whisper-cpp)"
  command -v llama-bench >/dev/null && say "  ok       llama-bench" || say "  missing  llama-bench (llamabench check only: brew install llama.cpp)"
  say ""; say "Models found:"
  for pair in "Gemma 3 4B|$GEMMA_MODEL|$GEMMA_PATTERN" "Qwen 3.5 9B|$QWEN9_MODEL|$QWEN9_PATTERN" "Qwen3.8 27B 4-bit|$QWEN27_MODEL|$QWEN27_PATTERN" \
              "27B 5-bit||qwen3\\.8-27b-mlx-5bit" "27B 6-bit||qwen3\\.8-27b-mlx-6bit" "27B 8-bit||qwen3\\.8-27b-mlx-8bit" "MoE 30B-A3B|$MOE_MODEL|$MOE_PATTERN"; do
    parts=("${(@s:|:)pair}")
    key=$(resolve_model "${parts[2]}" "${parts[3]}")
    if [[ -n $key ]]; then say "  ${parts[1]}: $key | $(model_meta "$key")"; else say "  ${parts[1]}: not downloaded"; fi
  done
  say ""; say "All downloaded LLMs (use these keys with GEMMA_MODEL= etc. if a match is wrong):"
  models_json | jq -r '.models[]? | select(.type=="llm") | "  \(.key)   [\(.format // "?") \(.quantization.name // "?"), \((.size_bytes // 0)/1e9*100|floor/100) GB]"' | tee -a "$REPORT"
  say ""; say "Saved: $REPORT"
  rm -f "$CSV"; cleanup; exit 0
fi

# Copy the right model builds onto this Mac first if they're missing (from the kit / test drive).
# Same builds on every Mac, no separate load step. NOFETCH=1 to skip.
fetch_models() {
  local -a want
  case $CMD in
    gemma)               want=(gemma-3-4b-it-GGUF) ;;
    qwen9b|coding|agents) want=(Qwen3.5-9B-MLX-4bit) ;;
    qwen27b)             want=(Qwen3.8-27B-MLX-4bit) ;;
    ladder)              want=(Qwen3.8-27B-MLX-4bit Qwen3.8-27B-MLX-5bit Qwen3.8-27B-MLX-6bit Qwen3.8-27B-MLX-8bit) ;;
    core|all)            want=(gemma-3-4b-it-GGUF Qwen3.5-9B-MLX-4bit Qwen3.8-27B-MLX-4bit) ;;
    *) return 0 ;;
  esac
  [[ $CMD == gemma && -n $GEMMA_MODEL ]] && return 0
  say ""; say "Checking the test models are on this Mac..."
  zsh "$SCRIPT_DIR/att-models.zsh" get $want 2>&1 | tee -a "$REPORT"
  # Gemma: LM Studio groups the MLX and GGUF builds under one name (google/gemma-3-4b) and
  # loads the MLX one. Set the other Gemma 3 4B builds aside so only the GGUF is left.
  if (( ${want[(I)gemma-3-4b-it-GGUF]} )) && [[ -z $GEMMA_MODEL ]]; then
    zsh "$SCRIPT_DIR/att-models.zsh" park gemma-3-4b-it-GGUF '*gemma-3-4b*' 2>&1 | tee -a "$REPORT"
  fi
  return 0
}
(( ${NOFETCH:-0} )) || fetch_models

[[ $CMD != (whisper|llamabench) ]] && ensure_server
preflight
caffeinate -dims -w $$ &

if [[ $PURGE == 1 || $POWER == 1 ]]; then
  print ""
  print "Enter your Mac password once. It's used to measure watts (powermetrics) and cold model loads (purge)."
  print "(Run with PURGE=0 POWER=0 in front to skip this.)"
  if sudo -v; then
    HAVE_SUDO=1
    { trap - INT TERM; while true; do sudo -n true 2>/dev/null; sleep 50; done } &
    SUDO_KEEP=$!
  fi
fi

ATT_KEEP="LM Studio${ATT_KEEP:+,$ATT_KEEP}" att_cooldown
T_START=$EPOCHSECONDS
case $CMD in
  gemma)      test_gemma ;;
  qwen9b)     test_qwen9b ;;
  qwen27b)    test_qwen27b ;;
  ladder)     test_ladder ;;
  moe)        test_moe ;;
  coding)     test_coding ;;
  agents)     test_agents ;;
  whisper)    test_whisper ;;
  llamabench) test_llamabench ;;
  core)       test_gemma; test_qwen9b; test_qwen27b; test_ladder ;;
  all)        test_gemma; test_qwen9b; test_qwen27b; test_ladder; test_moe; test_coding; test_agents; test_whisper; test_llamabench ;;
esac

say ""
att_card_start "LM Studio: $CMD"
say "================= SHEET-READY (Adam Talks Tech Mac Tests) ================="
say "Values after the label are tab separated so they paste across columns. Medians of $RUNS runs."
for line in $SHEET_LINES; do say "$line"; done
if (( ${#EXTRA_LINES} )); then
  say ""; say "Extra detail (not in the sheet):"
  for line in $EXTRA_LINES; do say "  $line"; done
fi
say "==========================================================================="
say "Done in $(( (EPOCHSECONDS - T_START) / 60 )) min.  Saved:"
say "  $REPORT"
say "  $CSV   (every run)"
say "  $ALL_CSV   (every Mac, every run - point RESULTS_DIR at a shared folder)"
att_card_end
cleanup
