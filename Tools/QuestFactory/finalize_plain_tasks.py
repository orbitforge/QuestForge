#!/usr/bin/env python3
"""
Finalize plain QuestForge tasks.

Purpose:
- Read Arbiter-clean extracted tasks.
- Preserve factual task structure without running the flavor model.
- Produce assembler-ready task records for questforge_factory.py.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path
from typing import Any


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


def load_tasks(path: Path) -> list[dict[str, Any]]:
    payload = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(payload, list):
        raise SystemExit(f"{path} must contain a JSON array.")

    tasks: list[dict[str, Any]] = []
    for index, item in enumerate(payload):
        if not isinstance(item, dict):
            raise SystemExit(f"Task at index {index} must be a JSON object.")
        tasks.append(item)

    if not tasks:
        raise SystemExit(f"{path} did not contain any tasks.")

    return tasks


def safe_text(value: Any, fallback: str) -> str:
    text = str(value or "").strip()
    return text if text else fallback


def category_tag(category: str) -> str:
    tag = category.replace("Ops", "").strip().lower()
    return tag or "general"


def finalize_task(task: dict[str, Any], index: int) -> dict[str, Any]:
    title = safe_text(task.get("title"), f"Task {index + 1}")
    category = safe_text(task.get("category"), "GeneralOps")
    objectives = task.get("objectives") or [title]

    if not isinstance(objectives, list):
        objectives = [str(objectives)]

    clean_objectives = [str(item).strip() for item in objectives if str(item).strip()]
    if not clean_objectives:
        clean_objectives = [title]

    priority = PRIORITY_MAP.get(str(task.get("priority_hint", "unknown")).lower(), 2)

    return {
        "title": title,
        "description": safe_text(
            task.get("salience_hint"),
            safe_text(task.get("source_text"), title),
        ),
        "category": category,
        "tags": [category_tag(category)],
        "objectives": clean_objectives,
        "difficulty_tier": DIFFICULTY_MAP.get(
            str(task.get("difficulty_hint", "unknown")).lower(),
            2,
        ),
        "priority": priority,
        "urgency_level": URGENCY_MAP.get(priority, "low"),
        "due_date": task.get("due_date"),
        "due_time": task.get("due_time"),
        "source_text": task.get("source_text"),
    }


def main() -> None:
    parser = argparse.ArgumentParser(description="Create plain assembler-ready QuestForge task JSON.")
    parser.add_argument("--input", default="extracted_tasks_clean.json", help="Arbiter-clean task JSON.")
    parser.add_argument("--out", default="plain_tasks.json", help="Assembler-ready plain task JSON.")
    args = parser.parse_args()

    tasks = load_tasks(Path(args.input))
    finalized = [finalize_task(task, index) for index, task in enumerate(tasks)]
    Path(args.out).write_text(
        json.dumps(finalized, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )

    print("Finalized plain tasks.")
    print(f"Task count: {len(finalized)}")
    print(f"Wrote: {args.out}")
    print("Preserved objectives/category/source/dates from Arbiter output.")


if __name__ == "__main__":
    main()
