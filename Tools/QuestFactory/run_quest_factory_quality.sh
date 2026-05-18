#!/usr/bin/env bash
set -euo pipefail

ROOT="/Users/elbancol/Documents/Xcode/QuestForge/Tools/QuestFactory"
MLX="/Users/elbancol/Library/Python/3.9/bin/mlx_lm.generate"

cd "$ROOT"

rm -f questforge_import.json

echo ""
echo "🏭 QuestFactory Quality Run"
echo "=========================="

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

for entry in "${MODELS[@]}"; do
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
    --max-tokens 1200 \
    2>&1 | tee "model_auditions/${name}_raw.txt"
done

echo ""
echo "3/7 Running Arbiter Rick..."
python3 arbiter_rick.py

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

echo ""
echo "5/7 Running flavor model..."
"$MLX" \
  --model /Users/elbancol/AI/MLX-Models/gemma-3-12b-it-4bit \
  --prompt "$(cat flavor_prompt.md)" \
  --max-tokens 2400 \
  2>&1 | tee flavored_tasks_llm_raw.txt

echo ""
echo "6/7 Finalizing flavor and assembling QuestForge JSON..."
if python3 finalize_flavored_tasks.py; then
  python3 questforge_factory.py --input flavored_tasks.json --out questforge_import.json
else
  echo "WARNING: Flavor output could not be finalized; falling back to plain normalized tasks."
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
