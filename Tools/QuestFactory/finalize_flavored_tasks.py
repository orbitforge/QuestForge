#!/usr/bin/env python3
"""
Finalize flavored QuestForge tasks.

Purpose:
- Read Arbiter-clean extracted tasks.
- Read raw LLM flavor output.
- Keep flavor where it belongs: title, description, tags.
- Preserve factual scaffolding from Arbiter: objectives, category, source_text, due_date, due_time.
- Produce flavored_tasks.json for the deterministic QuestForge assembler.

This prevents the flavor model from collapsing subtasks/objectives.
"""

from __future__ import annotations

import json
import re
from pathlib import Path
from typing import Any


EXTRACTED_PATH = Path("extracted_tasks_clean.json")
FLAVOR_RAW_PATH = Path("flavored_tasks_llm_raw.txt")
OUTPUT_PATH = Path("flavored_tasks.json")


DIFFICULTY_MAP = {
    "tiny": 1,
    "small": 2,
    "medium": 3,
    "large": 5,
    "epic": 7,
    "unknown": 2,
}

PRIORITY_MAP = {
    "low": 1,
    "normal": 2,
    "high": 3,
    "critical": 4,
    "unknown": 2,
}

URGENCY_MAP = {
    1: "low",
    2: "low",
    3: "moderate",
    4: "critical",
}


def load_json(path: Path) -> Any:
    return json.loads(path.read_text(encoding="utf-8"))


def extract_json_array(raw_text: str) -> list[dict[str, Any]]:
    raw_text = re.sub(r"<think>.*?</think>", "", raw_text, flags=re.DOTALL)

    start = raw_text.find("[")
    end = raw_text.rfind("]")

    if start == -1 or end == -1 or end <= start:
        raise SystemExit(f"Could not find JSON array in {FLAVOR_RAW_PATH}")

    payload = json.loads(raw_text[start:end + 1])

    if not isinstance(payload, list):
        raise SystemExit("Flavor output was not a JSON array.")

    for index, item in enumerate(payload):
        if not isinstance(item, dict):
            raise SystemExit(f"Flavor output item {index} was not an object.")

    return payload


def clean_tags(value: Any, fallback_category: str) -> list[str]:
    if isinstance(value, str):
        raw_tags = [part.strip() for part in value.split(",")]
    elif isinstance(value, list):
        raw_tags = [str(item).strip() for item in value]
    else:
        raw_tags = []

    blocked = {"short", "useful", "task", "quest", "todo", "general"}
    seen: set[str] = set()
    tags: list[str] = []

    for tag in raw_tags:
        key = tag.lower()
        if not key or key in blocked or key in seen:
            continue
        seen.add(key)
        tags.append(tag)

    category_tag = fallback_category.replace("Ops", "").lower()
    if category_tag and category_tag not in seen:
        tags.insert(0, category_tag)

    return tags[:5]


def safe_text(value: Any, fallback: str) -> str:
    text = str(value or "").strip()
    return text if text else fallback


def finalize_task(extracted: dict[str, Any], flavored: dict[str, Any], index: int) -> dict[str, Any]:
    difficulty_hint = str(extracted.get("difficulty_hint", "unknown")).lower()
    priority_hint = str(extracted.get("priority_hint", "unknown")).lower()

    difficulty_tier = DIFFICULTY_MAP.get(difficulty_hint, 2)
    priority = PRIORITY_MAP.get(priority_hint, 2)
    urgency_level = URGENCY_MAP.get(priority, "low")

    title = safe_text(flavored.get("title"), extracted.get("title", f"Quest {index + 1}"))
    description = safe_text(
        flavored.get("description"),
        extracted.get("salience_hint") or extracted.get("title", ""),
    )

    category = safe_text(extracted.get("category"), "GeneralOps")
    objectives = extracted.get("objectives") or [extracted.get("title", title)]

    return {
        "title": title,
        "description": description,
        "category": category,
        "tags": clean_tags(flavored.get("tags"), category),
        "objectives": objectives,
        "difficulty_tier": difficulty_tier,
        "priority": priority,
        "urgency_level": urgency_level,
        "due_date": extracted.get("due_date"),
        "due_time": extracted.get("due_time"),
        "source_text": extracted.get("source_text"),
    }


def main() -> None:
    extracted_tasks = load_json(EXTRACTED_PATH)
    raw_flavor = FLAVOR_RAW_PATH.read_text(encoding="utf-8")
    flavored_tasks = extract_json_array(raw_flavor)

    if not isinstance(extracted_tasks, list):
        raise SystemExit("extracted_tasks_clean.json must contain a JSON array.")

    if len(extracted_tasks) != len(flavored_tasks):
        raise SystemExit(
            f"Task count mismatch: extracted={len(extracted_tasks)} flavored={len(flavored_tasks)}"
        )

    finalized = [
        finalize_task(extracted, flavored, index)
        for index, (extracted, flavored) in enumerate(zip(extracted_tasks, flavored_tasks))
    ]

    OUTPUT_PATH.write_text(
        json.dumps(finalized, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )

    print("Finalized flavored tasks.")
    print(f"Task count: {len(finalized)}")
    print(f"Wrote: {OUTPUT_PATH}")
    print("Preserved objectives/category/source/dates from Arbiter output.")


if __name__ == "__main__":
    main()
