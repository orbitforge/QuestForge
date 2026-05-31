#!/usr/bin/env bash
set -euo pipefail

ROOT="/Users/elbancol/Documents/Xcode/QuestForge/Tools/QuestFactory"
MLX="${MLX:-/Users/elbancol/.local/bin/mlx_lm.generate}"
EXTRACTOR_MAX_TOKENS="${QUESTFACTORY_EXTRACTOR_MAX_TOKENS:-6000}"
FLAVOR_MAX_TOKENS="${QUESTFACTORY_FLAVOR_MAX_TOKENS:-6000}"
ENABLE_THINKING="${QUESTFACTORY_ENABLE_THINKING:-0}"
CHUNK_ITEMS_PER_CALL="${QUESTFACTORY_CHUNK_ITEMS_PER_CALL:-0}"
EXTRACTOR_MODELS="${QUESTFACTORY_EXTRACTOR_MODELS:-all}"
FLAVOR_DIAGNOSTICS_FILE="${QUESTFACTORY_FLAVOR_DIAGNOSTICS_FILE:-flavor_stage_report.json}"

cd "$ROOT"

rm -f questforge_import.json

usage() {
  cat <<'TEXT'
Usage: ./run_quest_factory_quality.sh [--extractor-max-tokens N] [--flavor-max-tokens N] [--enable-thinking|--disable-thinking] [--chunk-items-per-call N] [--extractor-models LIST]

Options:
  --extractor-max-tokens N  Max generated tokens for each extractor model call (default: 6000).
  --flavor-max-tokens N     Max generated tokens for flavor model call (default: 6000).
  --enable-thinking         Request thinking mode (config-only toggle; local MLX flag wiring is TODO).
  --disable-thinking        Disable thinking mode request (default).
  --chunk-items-per-call N  Recommended chunk size for extraction scaffolding, 3-5 (0 disables note).
  --extractor-models LIST   Comma-separated extractor model names to audition (default: all).
TEXT
}

while [ "$#" -gt 0 ]; do
  case "$1" in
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
export QUESTFACTORY_FLAVOR_DIAGNOSTICS_FILE="$FLAVOR_DIAGNOSTICS_FILE"

echo ""
echo "🏭 QuestFactory Quality Run"
echo "=========================="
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

if [ ! -f raw_tasks.txt ]; then
  echo "ERROR: raw_tasks.txt not found."
  echo "Create raw_tasks.txt first, then rerun."
  exit 1
fi

echo ""
echo "1/7 Building extractor prompt..."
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
- Create 1–3 concrete objectives per task.
- Use 1 objective only for truly atomic tasks.
- Use 2–3 objectives when the task naturally has setup/action/finish steps.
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

echo ""
echo "2/7 Running extractor model auditions..."
mkdir -p model_auditions
rm -f model_auditions/*_raw.txt

MODELS=(
  "qwen3_4b|/Users/elbancol/AI/MLX-Models/qwen3_4b_instruct_2507_4bit"
  "qwen3_14b|/Users/elbancol/AI/MLX-Models/Qwen3-14B-4bit"
  "gemma3_text_12b|/Users/elbancol/AI/MLX-Models/gemma-3-text-12b-it-4bit"
  "gemma3_12b|/Users/elbancol/AI/MLX-Models/gemma-3-12b-it-4bit"
  "llama3_1_8b|/Users/elbancol/AI/MLX-Models/Llama-3.1-8B-Instruct-4bit"
)

SELECTED_MODELS=()
if [ "$EXTRACTOR_MODELS" = "all" ]; then
  SELECTED_MODELS=("${MODELS[@]}")
else
  normalized=",${EXTRACTOR_MODELS// /},"
  for entry in "${MODELS[@]}"; do
    name="${entry%%|*}"
    if [[ "$normalized" == *",$name,"* ]]; then
      SELECTED_MODELS+=("$entry")
    fi
  done
fi

if [ "${#SELECTED_MODELS[@]}" -eq 0 ]; then
  echo "ERROR: --extractor-models did not match any known model names."
  echo "Known models: qwen3_4b,qwen3_14b,gemma3_text_12b,gemma3_12b,llama3_1_8b"
  exit 2
fi

for entry in "${SELECTED_MODELS[@]}"; do
  name="${entry%%|*}"
  model="${entry#*|}"

  echo ""
  echo "🧪 Extractor audition: $name"

  if [ ! -d "$model" ]; then
    echo "SKIP: model path not found: $model" | tee "model_auditions/${name}_raw.txt"
    continue
  fi

  "$MLX" \
    --model "$model" \
    --prompt "$(cat extractor_prompt.md)" \
    --max-tokens "$EXTRACTOR_MAX_TOKENS" \
    2>&1 | tee "model_auditions/${name}_raw.txt"
done

echo ""
echo "3/7 Running Arbiter Rick..."
python3 arbiter_rick.py --max-output-tokens "$EXTRACTOR_MAX_TOKENS"

echo ""
echo "4/7 Building flavor prompt..."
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

# TODO(flavor_chunking): flavor 3-5 tasks per call, validate each chunk, merge successful chunks, and fallback per chunk.
echo ""
echo "5/7 Running flavor model..."
"$MLX" \
  --model /Users/elbancol/AI/MLX-Models/gemma-3-12b-it-4bit \
  --prompt "$(cat flavor_prompt.md)" \
  --max-tokens "$FLAVOR_MAX_TOKENS" \
  2>&1 | tee flavored_tasks_llm_raw.txt

mark_flavor_fallback_used() {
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

echo ""
echo "6/7 Finalizing flavor and assembling QuestForge JSON..."
if python3 finalize_flavored_tasks.py --max-output-tokens "$FLAVOR_MAX_TOKENS" --report "$FLAVOR_DIAGNOSTICS_FILE"; then
  python3 questforge_factory.py --input flavored_tasks.json --out questforge_import.json
else
  print_flavor_fallback_warning
  mark_flavor_fallback_used
  python3 finalize_plain_tasks.py --input extracted_tasks_clean.json --out plain_tasks.json
  python3 questforge_factory.py --input plain_tasks.json --out questforge_import.json
fi

echo ""
echo "7/7 Copying QuestForge import JSON to clipboard..."
if command -v pbcopy >/dev/null 2>&1; then
  pbcopy < questforge_import.json
else
  echo "Clipboard copy skipped: pbcopy not found."
fi

echo ""
echo "✅ QuestFactory Quality Run complete."
echo "Output: $ROOT/questforge_import.json"
echo "Copied to clipboard if pbcopy was available."
echo ""
echo "Next: Paste into QuestForge → Import Quests"
echo ""
echo "Downstream robustness before upstream abundance."
echo "Don’t automate the ore drill until the smelter stops exploding."
