#!/usr/bin/env python3
"""Write a structured QuestFactory benchmark report."""

from __future__ import annotations

import argparse
import json
from datetime import datetime, timezone
from pathlib import Path
from typing import Any


ROOT = Path(__file__).resolve().parent


def iso_from_epoch(value: float) -> str:
    return datetime.fromtimestamp(value, timezone.utc).isoformat().replace("+00:00", "Z")


def load_json(path: Path) -> Any:
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (FileNotFoundError, json.JSONDecodeError):
        return None


def count_items(payload: Any) -> int | None:
    if isinstance(payload, list):
        return len(payload)
    if isinstance(payload, dict):
        tasks = payload.get("tasks")
        if isinstance(tasks, list):
            return len(tasks)
        quests = payload.get("quests")
        if isinstance(quests, list):
            return len(quests)
    return None


def read_jsonl(path: Path | None) -> list[dict[str, Any]]:
    if path is None or not path.exists():
        return []

    rows: list[dict[str, Any]] = []
    for line in path.read_text(encoding="utf-8").splitlines():
        if not line.strip():
            continue
        try:
            payload = json.loads(line)
        except json.JSONDecodeError:
            continue
        if isinstance(payload, dict):
            rows.append(payload)
    return rows


def read_models(path: Path | None) -> list[str]:
    if path is None or not path.exists():
        return []
    return [line.strip() for line in path.read_text(encoding="utf-8").splitlines() if line.strip()]


def dedupe(values: list[str]) -> list[str]:
    seen: set[str] = set()
    result: list[str] = []
    for value in values:
        if value in seen:
            continue
        seen.add(value)
        result.append(value)
    return result


def collect_arbiter_details(
    arbiter_report: Any,
) -> tuple[
    str | None,
    list[str],
    list[str],
    list[str],
    int | None,
    bool,
    list[str],
    dict[str, str],
]:
    if not isinstance(arbiter_report, dict):
        return None, [], [], [], None, False, [], {}

    winner = arbiter_report.get("winner")
    models: list[str] = []
    warnings: list[str] = []
    errors: list[str] = []
    max_output_tokens = arbiter_report.get("max_output_tokens")
    suspected_truncation = False
    truncation_reasons: list[str] = []
    model_failure_type: dict[str, str] = {}

    for correction in arbiter_report.get("corrections", []):
        if not isinstance(correction, dict):
            continue
        task_index = correction.get("task_index")
        field = correction.get("field")
        before = correction.get("before")
        after = correction.get("after")
        reason = correction.get("reason")
        warnings.append(
            f"arbiter correction task[{task_index}] {field}: {before!r} -> {after!r}"
            + (f" ({reason})" if isinstance(reason, str) and reason else "")
        )

    for candidate in arbiter_report.get("candidates", []):
        if not isinstance(candidate, dict):
            continue
        model_name = candidate.get("model_name")
        if isinstance(model_name, str) and model_name:
            models.append(model_name)
        truncation_flag = candidate.get("suspected_truncation")
        if truncation_flag is True:
            suspected_truncation = True
            reason = candidate.get("truncation_reason")
            if isinstance(reason, str) and reason:
                truncation_reasons.append(f"{model_name}: {reason}")
        failure_type = candidate.get("model_failure_type")
        if isinstance(model_name, str) and model_name and isinstance(failure_type, str) and failure_type:
            model_failure_type[model_name] = failure_type
        for warning in candidate.get("warnings", []):
            if isinstance(warning, str) and warning:
                warnings.append(f"{model_name}: {warning}")
        fatal_error = candidate.get("fatal_error")
        if isinstance(fatal_error, str) and fatal_error:
            errors.append(f"{model_name}: {fatal_error}")

    if not isinstance(max_output_tokens, int):
        max_output_tokens = None

    return (
        winner if isinstance(winner, str) else None,
        models,
        warnings,
        errors,
        max_output_tokens,
        suspected_truncation,
        dedupe(truncation_reasons),
        model_failure_type,
    )


def input_metrics(path: Path) -> tuple[int | None, int | None]:
    try:
        text = path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return None, None
    return len(text), len(text.splitlines())


def to_bool_or_none(value: Any) -> bool | None:
    if isinstance(value, bool):
        return value
    if isinstance(value, int):
        return bool(value)
    if isinstance(value, str):
        lowered = value.strip().lower()
        if lowered in {"true", "1", "yes", "y"}:
            return True
        if lowered in {"false", "0", "no", "n"}:
            return False
    return None


def collect_flavor_details(flavor_report: Any) -> tuple[int | None, bool | None, list[str], str | None, bool | None]:
    if not isinstance(flavor_report, dict):
        return None, None, [], None, None

    max_tokens = flavor_report.get("flavor_max_tokens")
    if not isinstance(max_tokens, int):
        max_tokens = None

    suspected_truncation = to_bool_or_none(flavor_report.get("flavor_suspected_truncation"))

    truncation_reasons_value = flavor_report.get("flavor_truncation_reason")
    truncation_reasons: list[str] = []
    if isinstance(truncation_reasons_value, str) and truncation_reasons_value:
        truncation_reasons = [truncation_reasons_value]
    elif isinstance(truncation_reasons_value, list):
        truncation_reasons = [str(item) for item in truncation_reasons_value if isinstance(item, str) and item]

    failure_type = flavor_report.get("flavor_failure_type")
    if not isinstance(failure_type, str) or not failure_type:
        failure_type = None

    fallback_used = to_bool_or_none(flavor_report.get("flavor_fallback_used"))

    return max_tokens, suspected_truncation, dedupe(truncation_reasons), failure_type, fallback_used


def main() -> None:
    parser = argparse.ArgumentParser(description="Write QuestFactory benchmark JSON.")
    parser.add_argument("--run-id", required=True)
    parser.add_argument("--mode", required=True)
    parser.add_argument("--started-epoch", required=True, type=float)
    parser.add_argument("--finished-epoch", required=True, type=float)
    parser.add_argument("--exit-status", required=True, type=int)
    parser.add_argument("--stage-timings")
    parser.add_argument("--model-timings")
    parser.add_argument("--models-attempted")
    parser.add_argument("--flavor-max-tokens", type=int)
    parser.add_argument("--flavor-fallback-used", type=int, choices=[0, 1])
    parser.add_argument("--flavor-diagnostics")
    parser.add_argument("--out", default="factory_run_report.json")
    args = parser.parse_args()

    raw_task_chars, raw_task_lines = input_metrics(ROOT / "raw_tasks.txt")
    extracted_tasks = load_json(ROOT / "extracted_tasks_clean.json")
    import_json_path = ROOT / "questforge_import.json"
    import_json = load_json(import_json_path)
    arbiter_report = load_json(ROOT / "arbiter_report.json")
    (
        arbiter_winner,
        arbiter_models,
        arbiter_warnings,
        arbiter_errors,
        max_output_tokens,
        suspected_truncation,
        truncation_reasons,
        model_failure_type,
    ) = collect_arbiter_details(arbiter_report)
    flavor_report = load_json(Path(args.flavor_diagnostics)) if args.flavor_diagnostics else None
    (
        flavor_max_tokens_from_diag,
        flavor_suspected_truncation,
        flavor_truncation_reasons,
        flavor_failure_type,
        flavor_fallback_used_from_diag,
    ) = collect_flavor_details(flavor_report)

    passed_models = read_models(Path(args.models_attempted)) if args.models_attempted else []
    models_attempted = dedupe(passed_models + arbiter_models)

    errors = list(arbiter_errors)
    if args.exit_status != 0:
        errors.append(f"run exited with status {args.exit_status}")

    if suspected_truncation:
        arbiter_warnings.append(
            "One or more extractor outputs appear truncated at/near the generation cap; treat as harness output-budget failure, not model inability."
        )

    flavor_fallback_used: bool | None
    if args.flavor_fallback_used is not None:
        flavor_fallback_used = bool(args.flavor_fallback_used)
    else:
        flavor_fallback_used = flavor_fallback_used_from_diag

    if flavor_fallback_used:
        arbiter_warnings.append("Flavor output fallback was used; plain normalized tasks assembled for import.")

    report = {
        "run_id": args.run_id,
        "mode": args.mode,
        "started_at": iso_from_epoch(args.started_epoch),
        "finished_at": iso_from_epoch(args.finished_epoch),
        "elapsed_seconds": round(args.finished_epoch - args.started_epoch, 6),
        "input_character_count": raw_task_chars,
        "input_line_count": raw_task_lines,
        "tasks_extracted": count_items(extracted_tasks),
        "quests_generated": count_items(import_json),
        "questforge_import_json_found": import_json_path.exists(),
        "max_output_tokens": max_output_tokens,
        "flavor_max_tokens": args.flavor_max_tokens if args.flavor_max_tokens is not None else flavor_max_tokens_from_diag,
        "flavor_suspected_truncation": flavor_suspected_truncation,
        "flavor_truncation_reason": flavor_truncation_reasons,
        "flavor_failure_type": flavor_failure_type,
        "flavor_fallback_used": flavor_fallback_used,
        "models_attempted": models_attempted,
        "arbiter_winner": arbiter_winner,
        "suspected_truncation": suspected_truncation,
        "truncation_reason": truncation_reasons,
        "model_failure_type": model_failure_type or None,
        "stage_timings": read_jsonl(Path(args.stage_timings)) if args.stage_timings else [],
        "model_timings": read_jsonl(Path(args.model_timings)) if args.model_timings else [],
        "warnings": arbiter_warnings,
        "errors": errors,
        "exit_status": args.exit_status,
    }

    output_path = ROOT / args.out
    output_path.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Wrote benchmark report: {output_path}")


if __name__ == "__main__":
    main()
