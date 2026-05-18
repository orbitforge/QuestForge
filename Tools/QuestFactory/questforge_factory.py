

#!/usr/bin/env python3
"""
QuestForge Factory

Boring deterministic assembler for QuestForge import JSON.

Purpose:
- Take already-extracted / already-flavored task records.
- Normalize safe defaults.
- Assemble valid QuestForge quest-package JSON.
- Avoid asking an LLM to remember final QuestForge field names.

This first version does NOT call an LLM.
It uses sample input so we can prove the final JSON belt works.
"""

from __future__ import annotations

import argparse
import json
import re
from dataclasses import dataclass, field
from datetime import date
from pathlib import Path
from typing import Any, Literal

from questforge_normalization import (
    normalize_category,
    normalize_due_date,
    normalize_due_time,
    is_valid_date_string,
    is_valid_time_string,
)


UrgencyLevel = Literal["low", "moderate", "critical"]
Status = Literal["active", "completed", "overdue", "dormant", "retired", "snoozed"]


@dataclass
class FlavoredTask:
    """Stable input shape for the deterministic assembler.

    This is the belt item the LLM flavor machine should eventually output.
    The assembler owns QuestForge's final import JSON shape.
    """

    title: str
    description: str = ""
    category: str = "GeneralOps"
    tags: list[str] = field(default_factory=list)
    objectives: list[str] = field(default_factory=list)
    difficulty_tier: int = 2
    priority: int = 2
    urgency_level: UrgencyLevel = "low"
    due_date: str | None = None
    due_time: str | None = None
    source_text: str | None = None


SLUG_MAX_LENGTH = 72
DEFAULT_XP_BASE = 50
DEFAULT_XP_PER_OBJECTIVE = 10
DEFAULT_OVERDUE_THRESHOLD_DAYS = 3
DEFAULT_OVERDUE_ESCALATION_DAYS = 3


SAMPLE_TASKS: list[FlavoredTask] = [
    FlavoredTask(
        title="Kitchen Entropy Suppression Run",
        description="Reset the kitchen before the countertop civilization develops agriculture.",
        category="HomeOps",
        tags=["home", "reset", "entropy-control"],
        objectives=[
            "Clear counters",
            "Load dishwasher",
            "Take out trash if needed",
        ],
        difficulty_tier=2,
        priority=2,
        urgency_level="low",
        due_date=date.today().isoformat(),
        due_time="18:00",
        source_text="clean the kitchen",
    ),
    FlavoredTask(
        title="QuestForge Factory Skeleton",
        description="Build the boring machine that makes valid QuestForge JSON so the LLM gremlins stay upstream.",
        category="MetaOps",
        tags=["questforge", "factory", "json"],
        objectives=[
            "Create QuestFactory tools folder",
            "Create deterministic assembler script",
            "Generate sample QuestForge import JSON",
        ],
        difficulty_tier=3,
        priority=3,
        urgency_level="moderate",
        due_date=date.today().isoformat(),
        due_time=None,
        source_text="make the boring machine",
    ),
]


def clamp_int(value: int, minimum: int, maximum: int, fallback: int) -> int:
    """Clamp an integer into a safe range, using fallback if conversion fails."""

    try:
        parsed = int(value)
    except (TypeError, ValueError):
        return fallback

    return max(minimum, min(maximum, parsed))


def normalize_urgency(value: str | None) -> UrgencyLevel:
    """Normalize loose urgency values to QuestForge's accepted values."""

    if not value:
        return "low"

    normalized = value.strip().lower()
    if normalized in {"critical", "urgent", "now", "emergency"}:
        return "critical"
    if normalized in {"moderate", "medium", "normal", "soon"}:
        return "moderate"
    return "low"


def normalize_tags(tags: list[str] | str | None) -> list[str]:
    """Return clean unique tags while preserving order."""

    if tags is None:
        return []

    if isinstance(tags, str):
        raw_tags = [part.strip() for part in tags.split(",")]
    else:
        raw_tags = [str(tag).strip() for tag in tags]

    seen: set[str] = set()
    clean_tags: list[str] = []

    for tag in raw_tags:
        if not tag:
            continue
        key = tag.lower()
        if key in seen:
            continue
        seen.add(key)
        clean_tags.append(tag)

    return clean_tags


def normalize_objectives(objectives: list[str] | None, fallback_title: str) -> list[dict[str, Any]]:
    """Convert objective strings into QuestForge objective objects."""

    clean_objectives: list[str] = []

    if objectives:
        for objective in objectives:
            text = str(objective).strip()
            if text:
                clean_objectives.append(text)

    if not clean_objectives:
        clean_objectives = [fallback_title]

    return [
        {
            "text": objective,
            "completed": False,
        }
        for objective in clean_objectives
    ]


def slugify(value: str) -> str:
    """Create a stable slug for importId generation."""

    lower = value.strip().lower()
    lower = re.sub(r"[^a-z0-9]+", "-", lower)
    lower = re.sub(r"-+", "-", lower).strip("-")

    if not lower:
        lower = "quest"

    return lower[:SLUG_MAX_LENGTH].strip("-") or "quest"


def make_import_id(task: FlavoredTask, index: int) -> str:
    """Create a stable importId from date, category, and source_text when available.

    Flavor titles can change between runs. source_text is the better identity anchor.
    """

    today = date.today().strftime("%Y%m%d")
    category_slug = slugify(task.category or "GeneralOps")
    identity_text = task.source_text or task.title
    identity_slug = slugify(identity_text)
    return f"qf-{today}-{category_slug}-{identity_slug}"


def assemble_quest(task: FlavoredTask, index: int) -> dict[str, Any]:
    """Assemble one FlavoredTask into QuestForge's QuestDTO import shape."""

    title = task.title.strip()
    if not title:
        raise ValueError(f"Task at index {index} is missing a title.")

    category, category_reason = normalize_category(task.category)
    if category_reason:
        print(f"WARNING: task[{index}] category correction: {category_reason}")

    normalized_date, date_reason = normalize_due_date(
        task.due_date,
        " ".join([task.source_text or "", task.title, " ".join(task.objectives)]),
        date.today(),
    )
    if date_reason and normalized_date != task.due_date:
        print(f"WARNING: task[{index}] due_date correction: {date_reason}")

    normalized_time, time_reason = normalize_due_time(
        task.due_time,
        " ".join([task.source_text or "", task.title, " ".join(task.objectives)]),
    )
    if time_reason and normalized_time != task.due_time:
        print(f"WARNING: task[{index}] due_time correction: {time_reason}")

    normalized_task = FlavoredTask(
        title=task.title,
        description=task.description,
        category=category,
        tags=task.tags,
        objectives=task.objectives,
        difficulty_tier=task.difficulty_tier,
        priority=task.priority,
        urgency_level=task.urgency_level,
        due_date=normalized_date,
        due_time=normalized_time,
        source_text=task.source_text,
    )

    quest: dict[str, Any] = {
        "importId": make_import_id(normalized_task, index),
        "title": title,
        "description": task.description.strip(),
        "category": category,
        "tags": normalize_tags(task.tags),
        "difficultyTier": clamp_int(task.difficulty_tier, 1, 7, 2),
        "xpBase": DEFAULT_XP_BASE,
        "xpPerObjective": DEFAULT_XP_PER_OBJECTIVE,
        "objectives": normalize_objectives(task.objectives, title),
        "status": "active",
        "overdueThresholdDays": DEFAULT_OVERDUE_THRESHOLD_DAYS,
        "overdueEscalationDays": DEFAULT_OVERDUE_ESCALATION_DAYS,
        "urgencyLevel": normalize_urgency(task.urgency_level),
        "priority": clamp_int(task.priority, 1, 4, 2),
    }

    if is_valid_date_string(normalized_date):
        quest["dueDate"] = normalized_date

        if is_valid_time_string(normalized_time):
            quest["dueTime"] = normalized_time

    return quest


def assemble_package(tasks: list[FlavoredTask]) -> list[dict[str, Any]]:
    """Assemble a list of FlavoredTask records into QuestForge package JSON."""

    return [assemble_quest(task, index) for index, task in enumerate(tasks)]


def load_json_file(input_path: Path) -> Any:
    """Load JSON from disk with a clear error if parsing fails."""

    try:
        return json.loads(input_path.read_text(encoding="utf-8"))
    except FileNotFoundError as exc:
        raise SystemExit(f"Input file not found: {input_path}") from exc
    except json.JSONDecodeError as exc:
        raise SystemExit(f"Invalid JSON in {input_path}: {exc}") from exc


def parse_flavored_task(raw: dict[str, Any], index: int) -> FlavoredTask:
    """Convert one loose JSON object into a FlavoredTask belt item."""

    if not isinstance(raw, dict):
        raise SystemExit(f"Task at index {index} must be a JSON object.")

    title = str(raw.get("title", "")).strip()
    if not title:
        raise SystemExit(f"Task at index {index} is missing required field: title")

    objectives_raw = raw.get("objectives", [])
    if isinstance(objectives_raw, str):
        objectives = [objectives_raw]
    elif isinstance(objectives_raw, list):
        objectives = [str(item).strip() for item in objectives_raw if str(item).strip()]
    else:
        objectives = []

    urgency = normalize_urgency(raw.get("urgency_level") or raw.get("urgencyLevel"))
    category, category_reason = normalize_category(raw.get("category", "GeneralOps"))
    if category_reason:
        print(f"WARNING: task[{index}] category correction: {category_reason}")

    context = " ".join(
        [
            str(raw.get("source_text") or raw.get("sourceText") or ""),
            title,
            " ".join(objectives),
        ]
    )
    due_date, date_reason = normalize_due_date(raw.get("due_date") or raw.get("dueDate"), context, date.today())
    if date_reason and due_date != (raw.get("due_date") or raw.get("dueDate")):
        print(f"WARNING: task[{index}] due_date correction: {date_reason}")
    due_time, time_reason = normalize_due_time(raw.get("due_time") or raw.get("dueTime"), context)
    if time_reason and due_time != (raw.get("due_time") or raw.get("dueTime")):
        print(f"WARNING: task[{index}] due_time correction: {time_reason}")

    return FlavoredTask(
        title=title,
        description=str(raw.get("description", "")).strip(),
        category=category,
        tags=normalize_tags(raw.get("tags", [])),
        objectives=objectives,
        difficulty_tier=clamp_int(
            raw.get("difficulty_tier", raw.get("difficultyTier", raw.get("difficulty", 2))),
            1,
            7,
            2,
        ),
        priority=clamp_int(raw.get("priority", 2), 1, 4, 2),
        urgency_level=urgency,
        due_date=due_date,
        due_time=due_time,
        source_text=raw.get("source_text") or raw.get("sourceText"),
    )


def load_flavored_tasks(input_path: Path) -> list[FlavoredTask]:
    """Load FlavoredTask records from a JSON file."""

    payload = load_json_file(input_path)

    if isinstance(payload, dict):
        raw_tasks = payload.get("tasks")
        if raw_tasks is None:
            raw_tasks = [payload]
    else:
        raw_tasks = payload

    if not isinstance(raw_tasks, list):
        raise SystemExit("Input JSON must be an array of tasks, a single task object, or an object with a tasks array.")

    tasks = [parse_flavored_task(raw, index) for index, raw in enumerate(raw_tasks)]
    if not tasks:
        raise SystemExit("Input JSON did not contain any tasks.")

    return tasks


def run_input(input_path: Path, output_path: Path) -> None:
    """Generate QuestForge import JSON from an external flavored task file."""

    tasks = load_flavored_tasks(input_path)
    package = assemble_package(tasks)
    write_json_file(output_path, package)
    print(f"Read flavored task input: {input_path}")
    print(f"Wrote QuestForge import package: {output_path}")
    print(f"Quest count: {len(package)}")


def write_json_file(output_path: Path, payload: Any) -> None:
    """Write formatted JSON to disk."""

    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_text(
        json.dumps(payload, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )


def run_sample(output_path: Path) -> None:
    """Generate sample QuestForge import JSON using built-in fake tasks."""

    package = assemble_package(SAMPLE_TASKS)
    write_json_file(output_path, package)
    print(f"Wrote QuestForge import package: {output_path}")
    print(f"Quest count: {len(package)}")


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Assemble deterministic QuestForge import JSON from stable task records."
    )
    parser.add_argument(
        "--sample",
        action="store_true",
        help="Generate sample QuestForge import JSON.",
    )
    parser.add_argument(
        "--input",
        help="Read flavored task records from a JSON file.",
    )
    parser.add_argument(
        "--out",
        default=None,
        help="Output JSON file path.",
    )

    args = parser.parse_args()

    if args.sample:
        run_sample(Path(args.out or "questforge_import_sample.json"))
        return

    if args.input:
        run_input(Path(args.input), Path(args.out or "questforge_import.json"))
        return

    parser.error("Nothing to do yet. Use --sample or --input flavored_tasks.json.")


if __name__ == "__main__":
    main()
