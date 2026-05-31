#!/usr/bin/env bash
set -euo pipefail

ROOT="/Users/elbancol/Documents/Xcode/QuestForge/Tools/QuestFactory"
MLX="${MLX:-/Users/elbancol/.local/bin/mlx_lm.generate}"
LLAMA3_1_8B="/Users/elbancol/AI/MLX-Models/Llama-3.1-8B-Instruct-4bit"
FLAVOR_MODEL="/Users/elbancol/AI/MLX-Models/gemma-3-12b-it-4bit"
EXTRACTOR_MAX_TOKENS="${QUESTFACTORY_EXTRACTOR_MAX_TOKENS:-6000}"
DEFAULT_FLAVOR_MAX_TOKENS_QUALITY=6000
DEFAULT_FLAVOR_MAX_TOKENS_QUICK=2400
FLAVOR_MAX_TOKENS="${QUESTFACTORY_FLAVOR_MAX_TOKENS:-}"
ENABLE_THINKING="${QUESTFACTORY_ENABLE_THINKING:-0}"
CHUNK_ITEMS_PER_CALL="${QUESTFACTORY_CHUNK_ITEMS_PER_CALL:-0}"
EXTRACTOR_MODELS="${QUESTFACTORY_EXTRACTOR_MODELS:-all}"
FLAVOR_FALLBACK_USED=0
FLAVOR_DIAGNOSTICS_FILE=""

cd "$ROOT"

MODE="quality"

usage() {
  cat <<'TEXT'
Usage: ./run_quest_factory.sh --mode quick|quality|plain|opera

Modes:
  quick    Single llama3_1_8b extractor, Arbiter Rick, flavor, finalizer, assembler.
  quality  Existing validated multi-model quality script.
  plain    Single llama3_1_8b extractor, Arbiter Rick, factual finalizer, assembler.
  opera    Experimental alias to quality for now.

Options:
  --extractor-max-tokens N  Max generated tokens for extractor model calls (default: 6000).
  --flavor-max-tokens N     Max generated tokens for flavor model calls (quality default: 6000; quick default: 2400).
  --enable-thinking         Request thinking mode (config-only toggle; MLX flag wiring TODO).
  --disable-thinking        Disable thinking mode request (default).
  --chunk-items-per-call N  Recommended chunk size for extraction scaffolding, 3-5 (0 disables note).
  --extractor-models LIST   Comma-separated quality extractor models (e.g. qwen3_4b,qwen3_14b). Default: all.
TEXT
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --mode)
      if [ "$#" -lt 2 ]; then
        echo "ERROR: --mode requires a value."
        usage
        exit 2
      fi
      MODE="$2"
      shift 2
      ;;
    --mode=*)
      MODE="${1#--mode=}"
      shift
      ;;
    -m)
      if [ "$#" -lt 2 ]; then
        echo "ERROR: -m requires a value."
        usage
        exit 2
      fi
      MODE="$2"
      shift 2
      ;;
    --extractor-max-tokens)
      if [ "$#" -lt 2 ]; then
        echo "ERROR: --extractor-max-tokens requires a value."
        usage
        exit 2
      fi
      EXTRACTOR_MAX_TOKENS="$2"
      shift 2
      ;;
    --extractor-max-tokens=*)
      EXTRACTOR_MAX_TOKENS="${1#--extractor-max-tokens=}"
      shift
      ;;
    --flavor-max-tokens)
      if [ "$#" -lt 2 ]; then
        echo "ERROR: --flavor-max-tokens requires a value."
        usage
        exit 2
      fi
      FLAVOR_MAX_TOKENS="$2"
      shift 2
      ;;
    --flavor-max-tokens=*)
      FLAVOR_MAX_TOKENS="${1#--flavor-max-tokens=}"
      shift
      ;;
    --enable-thinking)
      ENABLE_THINKING=1
      shift
      ;;
    --disable-thinking)
      ENABLE_THINKING=0
      shift
      ;;
    --chunk-items-per-call)
      if [ "$#" -lt 2 ]; then
        echo "ERROR: --chunk-items-per-call requires a value."
        usage
        exit 2
      fi
      CHUNK_ITEMS_PER_CALL="$2"
      shift 2
      ;;
    --chunk-items-per-call=*)
      CHUNK_ITEMS_PER_CALL="${1#--chunk-items-per-call=}"
      shift
      ;;
    --extractor-models)
      if [ "$#" -lt 2 ]; then
        echo "ERROR: --extractor-models requires a value."
        usage
        exit 2
      fi
      EXTRACTOR_MODELS="$2"
      shift 2
      ;;
    --extractor-models=*)
      EXTRACTOR_MODELS="${1#--extractor-models=}"
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "ERROR: Unknown argument: $1"
      usage
      exit 2
      ;;
  esac
done

MODE="$(printf "%s" "$MODE" | tr '[:upper:]' '[:lower:]')"

if [ -z "${FLAVOR_MAX_TOKENS// }" ]; then
  case "$MODE" in
    quick)
      FLAVOR_MAX_TOKENS="$DEFAULT_FLAVOR_MAX_TOKENS_QUICK"
      ;;
    *)
      FLAVOR_MAX_TOKENS="$DEFAULT_FLAVOR_MAX_TOKENS_QUALITY"
      ;;
  esac
fi

if ! [[ "$EXTRACTOR_MAX_TOKENS" =~ ^[0-9]+$ ]] || [ "$EXTRACTOR_MAX_TOKENS" -le 0 ]; then
  echo "ERROR: --extractor-max-tokens must be a positive integer."
  exit 2
fi

if ! [[ "$FLAVOR_MAX_TOKENS" =~ ^[0-9]+$ ]] || [ "$FLAVOR_MAX_TOKENS" -le 0 ]; then
  echo "ERROR: --flavor-max-tokens must be a positive integer."
  exit 2
fi

if ! [[ "$CHUNK_ITEMS_PER_CALL" =~ ^[0-9]+$ ]]; then
  echo "ERROR: --chunk-items-per-call must be an integer."
  exit 2
fi

if [ "$CHUNK_ITEMS_PER_CALL" -ne 0 ] && { [ "$CHUNK_ITEMS_PER_CALL" -lt 3 ] || [ "$CHUNK_ITEMS_PER_CALL" -gt 5 ]; }; then
  echo "ERROR: --chunk-items-per-call must be 0 or between 3 and 5."
  exit 2
fi

if [ -z "${EXTRACTOR_MODELS// }" ]; then
  echo "ERROR: --extractor-models cannot be empty."
  exit 2
fi

export QUESTFACTORY_EXTRACTOR_MAX_TOKENS="$EXTRACTOR_MAX_TOKENS"
export QUESTFACTORY_FLAVOR_MAX_TOKENS="$FLAVOR_MAX_TOKENS"
export QUESTFACTORY_ENABLE_THINKING="$ENABLE_THINKING"
export QUESTFACTORY_CHUNK_ITEMS_PER_CALL="$CHUNK_ITEMS_PER_CALL"
export QUESTFACTORY_EXTRACTOR_MODELS="$EXTRACTOR_MODELS"

REPORT_READY=0

now_epoch() {
  python3 -c 'import time; print(f"{time.time():.6f}")'
}

elapsed_between() {
  python3 -c 'import sys; print(f"{float(sys.argv[2]) - float(sys.argv[1]):.6f}")' "$1" "$2"
}

setup_benchmark_report() {
  RUN_ID="qf-$(date -u +%Y%m%dT%H%M%SZ)-$$"
  RUN_STARTED_EPOCH="$(now_epoch)"
  STAGE_TIMINGS_FILE="$ROOT/.factory_stage_timings_${RUN_ID}.jsonl"
  MODEL_TIMINGS_FILE="$ROOT/.factory_model_timings_${RUN_ID}.jsonl"
  MODELS_ATTEMPTED_FILE="$ROOT/.factory_models_attempted_${RUN_ID}.txt"
  FLAVOR_DIAGNOSTICS_FILE="$ROOT/.factory_flavor_diag_${RUN_ID}.json"

  : > "$STAGE_TIMINGS_FILE"
  : > "$MODEL_TIMINGS_FILE"
  : > "$MODELS_ATTEMPTED_FILE"
  REPORT_READY=1
}

write_benchmark_report() {
  local status="$1"
  local finished_epoch
  finished_epoch="$(now_epoch)"

  python3 write_factory_run_report.py \
    --run-id "$RUN_ID" \
    --mode "$MODE" \
    --started-epoch "$RUN_STARTED_EPOCH" \
    --finished-epoch "$finished_epoch" \
    --exit-status "$status" \
    --stage-timings "$STAGE_TIMINGS_FILE" \
    --model-timings "$MODEL_TIMINGS_FILE" \
    --models-attempted "$MODELS_ATTEMPTED_FILE" \
    --flavor-max-tokens "$FLAVOR_MAX_TOKENS" \
    --flavor-fallback-used "$FLAVOR_FALLBACK_USED" \
    --flavor-diagnostics "$FLAVOR_DIAGNOSTICS_FILE" \
    --out factory_run_report.json
}

on_exit() {
  local status="$?"
  trap - EXIT

  if [ "$REPORT_READY" = "1" ]; then
    set +e
    write_benchmark_report "$status"
    rm -f "$STAGE_TIMINGS_FILE" "$MODEL_TIMINGS_FILE" "$MODELS_ATTEMPTED_FILE" "$FLAVOR_DIAGNOSTICS_FILE"
  fi

  exit "$status"
}

record_model_attempted() {
  local model_name="$1"
  printf "%s\n" "$model_name" >> "$MODELS_ATTEMPTED_FILE"
}

record_stage_timing() {
  local stage_name="$1"
  local started_epoch="$2"
  local finished_epoch="$3"
  local status="$4"
  local elapsed
  elapsed="$(elapsed_between "$started_epoch" "$finished_epoch")"
  printf '{"name":"%s","started_epoch":%s,"finished_epoch":%s,"elapsed_seconds":%s,"status":%s}\n' \
    "$stage_name" "$started_epoch" "$finished_epoch" "$elapsed" "$status" >> "$STAGE_TIMINGS_FILE"
}

record_model_timing() {
  local stage_name="$1"
  local model_name="$2"
  local started_epoch="$3"
  local finished_epoch="$4"
  local status="$5"
  local elapsed
  elapsed="$(elapsed_between "$started_epoch" "$finished_epoch")"
  printf '{"stage":"%s","model":"%s","started_epoch":%s,"finished_epoch":%s,"elapsed_seconds":%s,"status":%s}\n' \
    "$stage_name" "$model_name" "$started_epoch" "$finished_epoch" "$elapsed" "$status" >> "$MODEL_TIMINGS_FILE"
}

time_stage() {
  local stage_name="$1"
  shift

  local started_epoch
  local finished_epoch
  local status
  started_epoch="$(now_epoch)"
  set +e
  "$@"
  status="$?"
  set -e
  finished_epoch="$(now_epoch)"
  record_stage_timing "$stage_name" "$started_epoch" "$finished_epoch" "$status"
  return "$status"
}

setup_benchmark_report
trap on_exit EXIT
export QUESTFACTORY_FLAVOR_DIAGNOSTICS_FILE="$FLAVOR_DIAGNOSTICS_FILE"

rm -f questforge_import.json

require_raw_tasks() {
  if [ ! -f raw_tasks.txt ]; then
    echo "ERROR: raw_tasks.txt not found."
    echo "Create raw_tasks.txt first, then rerun."
    exit 1
  fi
}

require_model() {
  local model_name="$1"
  local model_path="$2"

  if [ ! -d "$model_path" ]; then
    echo "ERROR: $model_name model path not found: $model_path"
    exit 1
  fi
}

copy_output_to_clipboard() {
  if command -v pbcopy >/dev/null 2>&1; then
    pbcopy < questforge_import.json
    echo "Copied to clipboard."
  else
    echo "Clipboard copy skipped: pbcopy not found."
  fi
}

build_extractor_prompt() {
  cat > extractor_prompt.md <<'TEXT'
You are the QuestForge Extractor Machine.

Convert messy human task language into neutral structured task records.

Rules:
- Extract only tasks that are actually present in the input.
- Do not add flavor, jokes, lore, or dramatic wording.
- Do not create tasks that are merely implied unless they are strongly required by the user's wording.
- Preserve the user's intent.
- Use concise task titles.
- Split clearly separate tasks into separate records.
- Keep objectives practical and literal.
- Create 1-3 concrete objectives per task.
- Use 1 objective only for truly atomic tasks.
- Use 2-3 objectives when the task naturally has setup/action/finish steps.
- Do not invent unrelated work.
- If a task needs a final placement/reminder step to prevent forgetting, you may include it as an objective.
- If a date or time is ambiguous, write the original phrase in uncertainties instead of guessing.
- Output JSON only.
- Do not wrap the JSON in markdown.
- Do not include commentary.

Output shape:
[
  {
    "source_text": "exact phrase or sentence from the user input",
    "title": "neutral task title",
    "objectives": ["literal objective 1", "literal objective 2"],
    "category": "HomeOps | FamilyOps | ClinicOps | ShopForgeOps | QuestForgeOps | MetaOps | GeneralOps",
    "due_date": "YYYY-MM-DD or null",
    "due_time": "HH:MM or null",
    "priority_hint": "low | normal | high | critical | unknown",
    "difficulty_hint": "tiny | small | medium | large | epic | unknown",
    "salience_hint": "short plain reason this task matters, or null",
    "uncertainties": ["anything ambiguous or missing"]
  }
]

Examples:
Input task: unload the dishwasher
Good objectives:
- Remove clean dishes from dishwasher
- Put dishes away in cabinets or drawers

Input task: move the laundry to the dryer
Good objectives:
- Move wet laundry from washer to dryer
- Start dryer cycle

Input task: print Cami's school papers before tomorrow morning
Good objectives:
- Find Cami's school papers
- Print the papers
- Place printed papers somewhere visible for tomorrow

Input:
TEXT

  cat raw_tasks.txt >> extractor_prompt.md
}

run_single_extractor() {
  local audition_dir="$1"
  local model_name="$2"
  local model_path="$3"

  mkdir -p "$audition_dir"
  rm -f "$audition_dir"/*_raw.txt

  echo ""
  echo "Extractor model: $model_name"
  record_model_attempted "$model_name"
  require_model "$model_name" "$model_path"

  local started_epoch
  local finished_epoch
  local status
  started_epoch="$(now_epoch)"
  set +e
  "$MLX" \
    --model "$model_path" \
    --prompt "$(cat extractor_prompt.md)" \
    --max-tokens "$EXTRACTOR_MAX_TOKENS" \
    2>&1 | tee "$audition_dir/${model_name}_raw.txt"
  status="$?"
  set -e
  finished_epoch="$(now_epoch)"
  record_model_timing "extractor" "$model_name" "$started_epoch" "$finished_epoch" "$status"
  return "$status"
}

build_flavor_prompt() {
  cat > flavor_prompt.md <<'TEXT'
You are the QuestForge Flavor Machine.

Your job:
Transform neutral extracted task records into high-salience QuestForge task records.

Rules:
- Preserve the original task facts.
- Do not add new tasks.
- Do not remove required objectives.
- Do not change category, due_date, due_time, priority_hint, or source_text.
- Make titles more memorable, but still clear.
- Make descriptions vivid, funny, and motivating.
- Keep flavor short and practical.
- Avoid cringe overload.
- Output JSON only.
- Do not wrap the JSON in markdown.
- Do not include commentary.
- Tags must describe domain, action, or context.
- Do not use generic tags like short, useful, task, quest, todo, or general.

Convert each input task into this output shape:
[
  {
    "title": "salient quest title",
    "description": "brief motivating description",
    "category": "same category from input",
    "tags": ["domain", "action", "context"],
    "objectives": ["same factual objectives, optionally clearer"],
    "difficulty_tier": 1,
    "priority": 2,
    "urgency_level": "low",
    "due_date": null,
    "due_time": null,
    "source_text": "same source_text from input"
  }
]

Mapping rules:
- difficulty_hint tiny -> difficulty_tier 1
- difficulty_hint small -> difficulty_tier 2
- difficulty_hint medium -> difficulty_tier 3
- difficulty_hint large -> difficulty_tier 5
- difficulty_hint epic -> difficulty_tier 7
- priority_hint low -> priority 1
- priority_hint normal -> priority 2
- priority_hint high -> priority 3
- priority_hint critical -> priority 4
- priority 1 -> urgency_level low
- priority 2 -> urgency_level low
- priority 3 -> urgency_level moderate
- priority 4 -> urgency_level critical
- Preserve null due_date as null.
- Preserve null due_time as null.
- If due_time exists, preserve it exactly.

Input JSON:
TEXT

  cat extracted_tasks_clean.json >> flavor_prompt.md
}

run_flavor_model() {
  record_model_attempted "gemma3_12b_flavor"
  require_model "flavor" "$FLAVOR_MODEL"

  local started_epoch
  local finished_epoch
  local status
  started_epoch="$(now_epoch)"
  set +e
  "$MLX" \
    --model "$FLAVOR_MODEL" \
    --prompt "$(cat flavor_prompt.md)" \
    --max-tokens "$FLAVOR_MAX_TOKENS" \
    2>&1 | tee flavored_tasks_llm_raw.txt
  status="$?"
  set -e
  finished_epoch="$(now_epoch)"
  record_model_timing "flavor" "gemma3_12b_flavor" "$started_epoch" "$finished_epoch" "$status"
  return "$status"
}

run_flavor_chunked_scaffold() {
  local chunk_size="$1"
  echo "TODO(flavor_chunking): chunk flavoring into ${chunk_size}-task calls, validate each chunk, merge, and fallback per chunk."
  return 1
}

mark_flavor_fallback_used() {
  FLAVOR_FALLBACK_USED=1
  python3 - "$FLAVOR_DIAGNOSTICS_FILE" <<'PY'
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
payload = {}
if path.exists():
    try:
        loaded = json.loads(path.read_text(encoding="utf-8"))
        if isinstance(loaded, dict):
            payload = loaded
    except json.JSONDecodeError:
        payload = {}

payload["flavor_fallback_used"] = True
path.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
PY
}

print_flavor_fallback_warning() {
  local summary
  summary="$(python3 - "$FLAVOR_DIAGNOSTICS_FILE" <<'PY'
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
if not path.exists():
    print("classification unavailable")
    raise SystemExit(0)

try:
    payload = json.loads(path.read_text(encoding="utf-8"))
except json.JSONDecodeError:
    print("classification unavailable")
    raise SystemExit(0)

if not isinstance(payload, dict):
    print("classification unavailable")
    raise SystemExit(0)

failure_type = payload.get("flavor_failure_type") or "unknown_failure"
suspected = bool(payload.get("flavor_suspected_truncation"))
reasons = payload.get("flavor_truncation_reason")
if isinstance(reasons, list):
    reason_text = "; ".join(str(item) for item in reasons if isinstance(item, str) and item)
elif isinstance(reasons, str):
    reason_text = reasons
else:
    reason_text = ""

if not reason_text:
    reason_text = payload.get("failure_detail") or "n/a"

print(f"{failure_type}; suspected_truncation={str(suspected).lower()}; reason={reason_text}")
PY
)"
  echo "WARNING: Flavor output could not be finalized (${summary}); falling back to plain normalized tasks."
}

finalize_flavor_and_assemble() {
  if python3 finalize_flavored_tasks.py --max-output-tokens "$FLAVOR_MAX_TOKENS" --report "$FLAVOR_DIAGNOSTICS_FILE"; then
    FLAVOR_FALLBACK_USED=0
    python3 questforge_factory.py --input flavored_tasks.json --out questforge_import.json
    return
  fi

  print_flavor_fallback_warning
  mark_flavor_fallback_used
  python3 finalize_plain_tasks.py --input extracted_tasks_clean.json --out plain_tasks.json
  python3 questforge_factory.py --input plain_tasks.json --out questforge_import.json
}

run_flavor_and_assemble() {
  echo ""
  echo "4/7 Building flavor prompt..."
  time_stage "build_flavor_prompt" build_flavor_prompt

  echo ""
  echo "5/7 Running flavor model..."
  time_stage "run_flavor_model" run_flavor_model

  echo ""
  echo "6/7 Finalizing flavor and assembling QuestForge JSON..."
  time_stage "finalize_flavor_and_assemble" finalize_flavor_and_assemble
}

finish_run() {
  local label="$1"

  echo ""
  echo "7/7 Copying QuestForge import JSON to clipboard..."
  time_stage "copy_output_to_clipboard" copy_output_to_clipboard

  echo ""
  echo "QuestFactory $label Run complete."
  echo "Output: $ROOT/questforge_import.json"
  echo ""
  echo "Next: Import generated quests from the Factory preview."
}

print_extractor_config() {
  echo "Extractor max output tokens: $EXTRACTOR_MAX_TOKENS"
  echo "Flavor max output tokens: $FLAVOR_MAX_TOKENS"
  if [ "$ENABLE_THINKING" = "1" ]; then
    echo "Thinking mode request: enabled (flag wiring TODO for local MLX wrapper)"
  else
    echo "Thinking mode request: disabled"
  fi
  if [ "$CHUNK_ITEMS_PER_CALL" -ge 3 ] && [ "$CHUNK_ITEMS_PER_CALL" -le 5 ]; then
    echo "Chunked extraction recommendation: ${CHUNK_ITEMS_PER_CALL} tasks per model call."
  fi
  echo "Extractor model selection: $EXTRACTOR_MODELS"
}

record_quality_models_attempted() {
  local known_models=("qwen3_4b" "qwen3_14b" "gemma3_text_12b" "gemma3_12b" "llama3_1_8b")
  local model_name

  if [ "$EXTRACTOR_MODELS" = "all" ]; then
    for model_name in "${known_models[@]}"; do
      record_model_attempted "$model_name"
    done
  else
    local normalized
    normalized=",${EXTRACTOR_MODELS// /},"
    for model_name in "${known_models[@]}"; do
      if [[ "$normalized" == *",$model_name,"* ]]; then
        record_model_attempted "$model_name"
      fi
    done
  fi

  record_model_attempted "gemma3_12b_flavor"
}

run_quick() {
  echo ""
  echo "QuestFactory Quick Run"
  echo "======================"
  print_extractor_config
  require_raw_tasks

  echo ""
  echo "1/7 Building extractor prompt..."
  time_stage "build_extractor_prompt" build_extractor_prompt

  echo ""
  echo "2/7 Running single extractor..."
  time_stage "run_single_extractor_llama3_1_8b" run_single_extractor "model_auditions" "llama3_1_8b" "$LLAMA3_1_8B"

  echo ""
  echo "3/7 Running Arbiter Rick..."
  time_stage "run_arbiter" python3 arbiter_rick.py --input-dir model_auditions --max-output-tokens "$EXTRACTOR_MAX_TOKENS"

  run_flavor_and_assemble
  finish_run "Quick"
}

run_plain() {
  echo ""
  echo "QuestFactory Plain Run"
  echo "======================"
  print_extractor_config
  require_raw_tasks

  echo ""
  echo "1/6 Building extractor prompt..."
  time_stage "build_extractor_prompt" build_extractor_prompt

  echo ""
  echo "2/6 Running single extractor..."
  time_stage "run_single_extractor_llama3_1_8b" run_single_extractor "model_auditions" "llama3_1_8b" "$LLAMA3_1_8B"

  echo ""
  echo "3/6 Running Arbiter Rick..."
  time_stage "run_arbiter" python3 arbiter_rick.py --input-dir model_auditions --max-output-tokens "$EXTRACTOR_MAX_TOKENS"

  echo ""
  echo "4/6 Finalizing plain tasks..."
  time_stage "finalize_plain_tasks" python3 finalize_plain_tasks.py --input extracted_tasks_clean.json --out plain_tasks.json

  echo ""
  echo "5/6 Assembling QuestForge JSON..."
  time_stage "assemble_questforge_import" python3 questforge_factory.py --input plain_tasks.json --out questforge_import.json

  echo ""
  echo "6/6 Copying QuestForge import JSON to clipboard..."
  time_stage "copy_output_to_clipboard" copy_output_to_clipboard

  echo ""
  echo "QuestFactory Plain Run complete."
  echo "Output: $ROOT/questforge_import.json"
  echo ""
  echo "Next: Import generated quests from the Factory preview."
}

case "$MODE" in
  quality)
    echo "QuestFactory wrapper selected mode: quality"
    print_extractor_config
    record_quality_models_attempted
    if [ "$ENABLE_THINKING" = "1" ]; then
      time_stage "quality_script" ./run_quest_factory_quality.sh \
        --extractor-max-tokens "$EXTRACTOR_MAX_TOKENS" \
        --flavor-max-tokens "$FLAVOR_MAX_TOKENS" \
        --chunk-items-per-call "$CHUNK_ITEMS_PER_CALL" \
        --extractor-models "$EXTRACTOR_MODELS" \
        --enable-thinking
    else
      time_stage "quality_script" ./run_quest_factory_quality.sh \
        --extractor-max-tokens "$EXTRACTOR_MAX_TOKENS" \
        --flavor-max-tokens "$FLAVOR_MAX_TOKENS" \
        --chunk-items-per-call "$CHUNK_ITEMS_PER_CALL" \
        --extractor-models "$EXTRACTOR_MODELS" \
        --disable-thinking
    fi
    ;;
  quick)
    echo "QuestFactory wrapper selected mode: quick"
    run_quick
    ;;
  plain)
    echo "QuestFactory wrapper selected mode: plain"
    run_plain
    ;;
  opera|full-goblin-opera|full_goblin_opera)
    echo "QuestFactory wrapper selected mode: opera"
    echo "Full Goblin Opera is experimental and currently aliases to Quality Mode."
    print_extractor_config
    record_quality_models_attempted
    if [ "$ENABLE_THINKING" = "1" ]; then
      time_stage "quality_script" ./run_quest_factory_quality.sh \
        --extractor-max-tokens "$EXTRACTOR_MAX_TOKENS" \
        --flavor-max-tokens "$FLAVOR_MAX_TOKENS" \
        --chunk-items-per-call "$CHUNK_ITEMS_PER_CALL" \
        --extractor-models "$EXTRACTOR_MODELS" \
        --enable-thinking
    else
      time_stage "quality_script" ./run_quest_factory_quality.sh \
        --extractor-max-tokens "$EXTRACTOR_MAX_TOKENS" \
        --flavor-max-tokens "$FLAVOR_MAX_TOKENS" \
        --chunk-items-per-call "$CHUNK_ITEMS_PER_CALL" \
        --extractor-models "$EXTRACTOR_MODELS" \
        --disable-thinking
    fi
    ;;
  *)
    echo "ERROR: Unknown QuestFactory mode: $MODE"
    usage
    exit 2
    ;;
esac
