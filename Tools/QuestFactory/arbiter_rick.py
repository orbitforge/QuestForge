#!/usr/bin/env python3
"""
Arbiter Rick v0.1a

Extractor-output judge for QuestForge Factory.

Purpose:
- Read raw one-shot LLM extractor outputs from model_auditions/*_raw.txt
- Scrub out the JSON array from noisy mlx_lm.generate output
- Normalize obvious junk like string "null"
- Score each candidate output
- Pick the best whole candidate
- Write extracted_tasks_clean.json
- Write arbiter_report.json

This is NOT the assembler.
This is the filter splitter / circuit network between extractor models and the flavor machine.
"""

from __future__ import annotations

import argparse
import json
import re
from datetime import date, timedelta
from dataclasses import dataclass, asdict
from pathlib import Path
from typing import Any

from questforge_normalization import (
    ALLOWED_CATEGORIES,
    normalize_category,
    normalize_due_date,
    normalize_due_time,
)

ALLOWED_PRIORITY_HINTS = {"low", "normal", "high", "critical", "unknown"}
ALLOWED_DIFFICULTY_HINTS = {"tiny", "small", "medium", "large", "epic", "unknown"}

DEFAULT_INPUT_DIR = Path("model_auditions")
DEFAULT_CLEAN_OUTPUT = Path("extracted_tasks_clean.json")
DEFAULT_REPORT_OUTPUT = Path("arbiter_report.json")

# Relative dates are anchored at runtime.
# Default: local system date.
# Override: --today YYYY-MM-DD.
TODAY = date.today()
TOMORROW = TODAY + timedelta(days=1)


@dataclass
class CandidateScore:
    model_name: str
    file_path: str
    score: int
    task_count: int
    warnings: list[str]
    fatal_error: str | None = None


@dataclass
class ArbiterCorrection:
    task_index: int
    field: str
    before: Any
    after: Any
    reason: str


def extract_json_array(raw_text: str) -> list[Any]:
    """Extract the first plausible JSON array from noisy model output."""

    # Remove common chain-of-thought blocks if present.
    raw_text = re.sub(r"<think>.*?</think>", "", raw_text, flags=re.DOTALL)

    start = raw_text.find("[")
    end = raw_text.rfind("]")

    if start == -1 or end == -1 or end <= start:
        raise ValueError("Could not find JSON array boundaries.")

    candidate = raw_text[start : end + 1]
    payload = json.loads(candidate)

    if not isinstance(payload, list):
        raise ValueError("Extracted payload is not a JSON array.")

    return payload


def normalize_nullish(value: Any) -> Any:
    """Convert common fake-null strings to real null."""

    if isinstance(value, str) and value.strip().lower() in {"null", "none", "nil", ""}:
        return None
    return value


def normalize_task(raw: dict[str, Any]) -> dict[str, Any]:
    """Normalize one extracted task object without making semantic leaps."""

    objectives = raw.get("objectives", [])
    if isinstance(objectives, str):
        objectives = [objectives]
    elif not isinstance(objectives, list):
        objectives = []

    clean_objectives = [str(obj).strip() for obj in objectives if str(obj).strip()]

    uncertainties = raw.get("uncertainties", [])
    if isinstance(uncertainties, str):
        uncertainties = [uncertainties]
    elif not isinstance(uncertainties, list):
        uncertainties = []

    clean_uncertainties = [str(item).strip() for item in uncertainties if str(item).strip()]

    category = str(raw.get("category", "GeneralOps")).strip() or "GeneralOps"
    priority_hint = str(raw.get("priority_hint", "unknown")).strip().lower() or "unknown"
    difficulty_hint = str(raw.get("difficulty_hint", "unknown")).strip().lower() or "unknown"

    return {
        "source_text": str(raw.get("source_text", "")).strip(),
        "title": str(raw.get("title", "")).strip(),
        "objectives": clean_objectives,
        "category": category,
        "due_date": normalize_nullish(raw.get("due_date")),
        "due_time": normalize_nullish(raw.get("due_time")),
        "priority_hint": priority_hint if priority_hint in ALLOWED_PRIORITY_HINTS else "unknown",
        "difficulty_hint": difficulty_hint if difficulty_hint in ALLOWED_DIFFICULTY_HINTS else "unknown",
        "salience_hint": normalize_nullish(raw.get("salience_hint")),
        "uncertainties": clean_uncertainties,
    }


def looks_like_school_family_task(task: dict[str, Any]) -> bool:
    text = " ".join(
        [
            task.get("source_text") or "",
            task.get("title") or "",
            " ".join(task.get("objectives") or []),
        ]
    ).lower()

    family_words = {"cami", "camila", "emi", "olga", "school", "homework", "papers"}
    return any(word in text for word in family_words) and "school" in text


def task_context_text(task: dict[str, Any]) -> str:
    return " ".join(
        [
            str(task.get("source_text") or ""),
            str(task.get("title") or ""),
            " ".join(str(item) for item in task.get("objectives") or []),
        ]
    )


def append_uncertainty(task: dict[str, Any], text: str) -> None:
    uncertainties = task.get("uncertainties")
    if not isinstance(uncertainties, list):
        uncertainties = []
    if text not in uncertainties:
        uncertainties.append(text)
    task["uncertainties"] = uncertainties


def report_due_date_before(value: Any) -> Any:
    if isinstance(value, str):
        try:
            if date.fromisoformat(value) < TODAY:
                return "past_due_date"
        except ValueError:
            return value
    return value


def apply_post_win_normalization(tasks: list[dict[str, Any]]) -> tuple[list[dict[str, Any]], list[ArbiterCorrection]]:
    """Apply conservative deterministic corrections after choosing the winning candidate."""

    corrections: list[ArbiterCorrection] = []
    normalized_tasks = [dict(task) for task in tasks]

    for index, task in enumerate(normalized_tasks):
        context = task_context_text(task)

        normalized_category, category_reason = normalize_category(task.get("category"))
        if task.get("category") != normalized_category:
            before = task.get("category")
            task["category"] = normalized_category
            corrections.append(
                ArbiterCorrection(
                    task_index=index,
                    field="category",
                    before=before,
                    after=normalized_category,
                    reason=category_reason or "Category normalized to QuestForge canonical category.",
                )
            )

        if looks_like_school_family_task(task) and task.get("category") != "FamilyOps":
            before = task.get("category")
            task["category"] = "FamilyOps"
            corrections.append(
                ArbiterCorrection(
                    task_index=index,
                    field="category",
                    before=before,
                    after="FamilyOps",
                    reason="Task mentions family/school context and is safer as FamilyOps.",
                )
            )

        normalized_date, date_reason = normalize_due_date(task.get("due_date"), context, TODAY)
        if task.get("due_date") != normalized_date:
            before = task.get("due_date")
            task["due_date"] = normalized_date
            corrections.append(
                ArbiterCorrection(
                    task_index=index,
                    field="due_date",
                    before=report_due_date_before(before),
                    after=normalized_date,
                    reason=date_reason or "Due date normalized.",
                )
            )
            if normalized_date is None:
                append_uncertainty(task, date_reason or "Due date could not be confidently resolved.")

        normalized_time, time_reason = normalize_due_time(task.get("due_time"), context)
        if task.get("due_time") != normalized_time:
            before = task.get("due_time")
            task["due_time"] = normalized_time
            corrections.append(
                ArbiterCorrection(
                    task_index=index,
                    field="due_time",
                    before=before,
                    after=normalized_time,
                    reason=time_reason or "Due time normalized.",
                )
            )
            append_uncertainty(task, time_reason or "Due time could not be confidently resolved.")

    return normalized_tasks, corrections

def has_specific_source_text(task: dict[str, Any], all_tasks: list[dict[str, Any]]) -> bool:
    source = task.get("source_text") or ""
    if not source:
        return False

    # Penalize if every task has the exact same long source sentence.
    matching = sum(1 for other in all_tasks if other.get("source_text") == source)
    if matching > 1 and len(source) > 80:
        return False

    return True


def score_candidate(tasks: list[dict[str, Any]], model_name: str, file_path: Path) -> CandidateScore:
    score = 0
    warnings: list[str] = []

    if tasks:
        score += min(len(tasks), 12) * 2
    if len(tasks) > 30:
        score -= (len(tasks) - 30) * 2
        warnings.append(f"Large task count {len(tasks)}; verify extraction did not over-split.")

    for index, task in enumerate(tasks):
        label = f"task[{index}]"

        if task.get("title"):
            score += 6
        else:
            score -= 20
            warnings.append(f"{label}: missing title.")

        if task.get("source_text"):
            score += 5
        else:
            score -= 10
            warnings.append(f"{label}: missing source_text.")

        if has_specific_source_text(task, tasks):
            score += 6
        else:
            score -= 6
            warnings.append(f"{label}: source_text is not specific enough.")

        if task.get("objectives"):
            score += 6
        else:
            score -= 8
            warnings.append(f"{label}: missing objectives.")

        category = task.get("category")
        normalized_category, category_reason = normalize_category(category)
        if normalized_category in ALLOWED_CATEGORIES:
            score += 5
            if category != normalized_category:
                warnings.append(f"{label}: {category_reason}")
        else:
            score -= 12
            warnings.append(f"{label}: invalid category {category!r}.")

        if looks_like_school_family_task(task):
            if category == "FamilyOps":
                score += 10
            elif category == "ShopForgeOps":
                score -= 12
                warnings.append(f"{label}: likely school/family task categorized as ShopForgeOps.")
            elif category in {"HomeOps", "GeneralOps"}:
                score -= 4
                warnings.append(f"{label}: likely school/family task should probably be FamilyOps.")

        due_date = task.get("due_date")
        due_time = task.get("due_time")
        context = task_context_text(task)

        if due_date is None:
            score += 2
        else:
            normalized_date, date_reason = normalize_due_date(due_date, context, TODAY)
            if normalized_date == due_date:
                score += 5
            elif normalized_date is not None:
                score += 1
                warnings.append(f"{label}: {date_reason}")
            else:
                score -= 4
                warnings.append(f"{label}: {date_reason}")

        if due_time is None:
            score += 2
        else:
            normalized_time, time_reason = normalize_due_time(due_time, context)
            if normalized_time == due_time:
                score += 5
            else:
                score -= 4
                warnings.append(f"{label}: {time_reason}")

        if task.get("priority_hint") in ALLOWED_PRIORITY_HINTS:
            score += 3
        else:
            score -= 4
            warnings.append(f"{label}: invalid priority_hint.")

        if task.get("difficulty_hint") in ALLOWED_DIFFICULTY_HINTS:
            score += 3
        else:
            score -= 4
            warnings.append(f"{label}: invalid difficulty_hint.")

    return CandidateScore(
        model_name=model_name,
        file_path=str(file_path),
        score=score,
        task_count=len(tasks),
        warnings=warnings,
    )


def load_candidate(path: Path) -> tuple[list[dict[str, Any]] | None, CandidateScore]:
    model_name = path.name.removesuffix("_raw.txt")

    try:
        raw_text = path.read_text(encoding="utf-8")
        raw_tasks = extract_json_array(raw_text)
        normalized_tasks = []

        for raw in raw_tasks:
            if not isinstance(raw, dict):
                raise ValueError("JSON array contains a non-object item.")
            normalized_tasks.append(normalize_task(raw))

        score = score_candidate(normalized_tasks, model_name, path)
        return normalized_tasks, score

    except Exception as exc:
        return None, CandidateScore(
            model_name=model_name,
            file_path=str(path),
            score=-9999,
            task_count=0,
            warnings=[],
            fatal_error=str(exc),
        )


def pick_best_candidate(input_dir: Path) -> tuple[list[dict[str, Any]], list[CandidateScore]]:
    files = sorted(input_dir.glob("*_raw.txt"))
    if not files:
        raise SystemExit(f"No *_raw.txt files found in {input_dir}")

    best_tasks: list[dict[str, Any]] | None = None
    scores: list[CandidateScore] = []

    for path in files:
        tasks, score = load_candidate(path)
        scores.append(score)

        if tasks is not None:
            if best_tasks is None or score.score > max(s.score for s in scores[:-1]):
                best_tasks = tasks

    if best_tasks is None:
        raise SystemExit("No valid candidate outputs could be parsed.")

    scores.sort(key=lambda item: item.score, reverse=True)
    return best_tasks, scores


def main() -> None:
    global TODAY, TOMORROW

    parser = argparse.ArgumentParser(description="Judge extractor model outputs for QuestForge Factory.")
    parser.add_argument("--input-dir", default=str(DEFAULT_INPUT_DIR), help="Directory containing *_raw.txt model outputs.")
    parser.add_argument("--out", default=str(DEFAULT_CLEAN_OUTPUT), help="Clean extracted task JSON output path.")
    parser.add_argument("--report", default=str(DEFAULT_REPORT_OUTPUT), help="Arbiter report JSON output path.")
    parser.add_argument("--today", help="Anchor relative dates with YYYY-MM-DD instead of local system date.")
    args = parser.parse_args()

    if args.today:
        try:
            TODAY = date.fromisoformat(args.today)
        except ValueError as exc:
            raise SystemExit(f"Invalid --today value {args.today!r}; expected YYYY-MM-DD.") from exc
        TOMORROW = TODAY + timedelta(days=1)

    input_dir = Path(args.input_dir)
    clean_output = Path(args.out)
    report_output = Path(args.report)

    best_tasks, scores = pick_best_candidate(input_dir)
    winner = scores[0]
    clean_tasks, corrections = apply_post_win_normalization(best_tasks)

    clean_output.write_text(
        json.dumps(clean_tasks, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )

    report = {
        "arbiter_version": "0.2a",
        "today_anchor": TODAY.isoformat(),
        "tomorrow_anchor": TOMORROW.isoformat(),
        "winner": winner.model_name,
        "winner_score": winner.score,
        "clean_output": str(clean_output),
        "corrections": [asdict(correction) for correction in corrections],
        "candidates": [asdict(score) for score in scores],
    }

    report_output.write_text(
        json.dumps(report, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )

    print("Arbiter Rick v0.2a judgment complete.")
    print(f"Winner: {winner.model_name}")
    print(f"Score: {winner.score}")
    print(f"Wrote clean tasks: {clean_output}")
    print(f"Wrote report: {report_output}")

    if corrections:
        print("\nPost-win corrections:")
        for correction in corrections:
            print(
                f"- task[{correction.task_index}] {correction.field}: "
                f"{correction.before!r} -> {correction.after!r} "
                f"({correction.reason})"
            )

    if winner.warnings:
        print("\nWinner warnings:")
        for warning in winner.warnings:
            print(f"- {warning}")


if __name__ == "__main__":
    main()
