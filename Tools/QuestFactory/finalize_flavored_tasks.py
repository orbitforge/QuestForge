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

import argparse
import json
import os
import re
from pathlib import Path
from typing import Any


EXTRACTED_PATH = Path("extracted_tasks_clean.json")
FLAVOR_RAW_PATH = Path("flavored_tasks_llm_raw.txt")
OUTPUT_PATH = Path("flavored_tasks.json")
REPORT_PATH = Path("flavor_stage_report.json")
NEAR_CAP_DELTA = 80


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


def strip_output_wrapper(raw_text: str) -> tuple[str, list[str]]:
    steps: list[str] = []
    text = raw_text

    no_think = re.sub(r"<think>.*?</think>", "", text, flags=re.DOTALL)
    if no_think != text:
        steps.append("strip_think_blocks")
        text = no_think

    no_stats = re.sub(r"\n=+\s*\nPrompt:\s*\d+\s+tokens.*$", "", text, flags=re.DOTALL)
    if no_stats != text:
        steps.append("strip_generation_footer")
        text = no_stats

    no_prefix = re.sub(r"^\s*=+\s*\n", "", text)
    if no_prefix != text:
        steps.append("strip_banner_prefix")
        text = no_prefix

    no_open_fence = re.sub(r"^\s*```(?:json)?\s*", "", text, flags=re.IGNORECASE)
    if no_open_fence != text:
        steps.append("strip_markdown_open_fence")
        text = no_open_fence

    no_close_fence = re.sub(r"\s*```\s*$", "", text)
    if no_close_fence != text:
        steps.append("strip_markdown_close_fence")
        text = no_close_fence

    return text.strip(), steps


def extract_generation_tokens(raw_text: str) -> int | None:
    match = re.search(r"Generation:\s*(\d+)\s+tokens", raw_text)
    if not match:
        return None
    try:
        return int(match.group(1))
    except ValueError:
        return None


def scan_json_state(text: str) -> tuple[bool, int, int]:
    in_string = False
    escaped = False
    open_arrays = 0
    open_objects = 0

    for char in text:
        if in_string:
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == '"':
                in_string = False
            continue

        if char == '"':
            in_string = True
        elif char == "[":
            open_arrays += 1
        elif char == "]":
            if open_arrays > 0:
                open_arrays -= 1
        elif char == "{":
            open_objects += 1
        elif char == "}":
            if open_objects > 0:
                open_objects -= 1

    return in_string, open_arrays, open_objects


def looks_like_truncated_parse_error(exc: json.JSONDecodeError, payload: str) -> bool:
    message = exc.msg.lower()
    trailing_distance = len(payload) - exc.pos
    return (
        "unterminated" in message
        or "unexpected end" in message
        or "eof" in message
        or ("expecting" in message and trailing_distance <= 6)
    )


def extract_first_json_array(cleaned_text: str) -> tuple[str, bool]:
    start = cleaned_text.find("[")
    if start == -1:
        raise ValueError("Could not find JSON array start '['.")

    in_string = False
    escaped = False
    depth = 0
    for index in range(start, len(cleaned_text)):
        char = cleaned_text[index]
        if in_string:
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == '"':
                in_string = False
            continue

        if char == '"':
            in_string = True
            continue
        if char == "[":
            depth += 1
            continue
        if char == "]":
            if depth > 0:
                depth -= 1
            if depth == 0:
                return cleaned_text[start : index + 1], True

    return cleaned_text[start:], False


def detect_truncation(
    raw_text: str,
    candidate: str,
    *,
    max_output_tokens: int | None,
    near_cap_delta: int,
    parse_error: json.JSONDecodeError | None,
    expected_task_count: int | None,
    parsed_task_count: int | None,
    has_closed_array: bool,
) -> tuple[bool, list[str], int | None]:
    reasons: list[str] = []
    generation_tokens = extract_generation_tokens(raw_text)

    near_generation_cap = (
        generation_tokens is not None
        and max_output_tokens is not None
        and generation_tokens >= max(1, max_output_tokens - near_cap_delta)
    )

    if not has_closed_array:
        reasons.append("missing_closing_array_bracket")

    in_string, open_arrays, open_objects = scan_json_state(candidate)
    if in_string:
        reasons.append("output_ends_mid_string")
    if open_arrays > 0:
        reasons.append("output_ends_mid_array")
    if open_objects > 0:
        reasons.append("output_ends_mid_object")

    if parse_error is not None:
        if looks_like_truncated_parse_error(parse_error, candidate):
            reasons.append(f"json_parse_unterminated_or_eof: {parse_error.msg}")
        elif near_generation_cap:
            reasons.append(f"json_parse_error_near_cap: {parse_error.msg}")

    if (
        expected_task_count is not None
        and parsed_task_count is not None
        and parsed_task_count < expected_task_count
    ):
        reasons.append("fewer_task_objects_than_expected")

    if near_generation_cap:
        reasons.append("generation_tokens_near_configured_max")

    unique_reasons = list(dict.fromkeys(reasons))
    structural_signal = any(
        reason.startswith(
            (
                "missing_closing_array_bracket",
                "output_ends_mid_",
                "json_parse_unterminated_or_eof",
                "fewer_task_objects_than_expected",
            )
        )
        for reason in unique_reasons
    )
    suspected = structural_signal or (
        near_generation_cap and any(reason.startswith("json_parse_") for reason in unique_reasons)
    )
    return suspected, unique_reasons, generation_tokens


def extract_json_array(raw_text: str) -> tuple[list[dict[str, Any]], dict[str, Any]]:
    cleaned, clean_steps = strip_output_wrapper(raw_text)
    candidate, has_closed_array = extract_first_json_array(cleaned)
    parse_error: json.JSONDecodeError | None = None
    payload: Any = None

    try:
        payload = json.loads(candidate)
    except json.JSONDecodeError as exc:
        parse_error = exc

    if parse_error is not None:
        raise parse_error

    if not isinstance(payload, list):
        raise ValueError("Flavor output was not a JSON array.")

    for index, item in enumerate(payload):
        if not isinstance(item, dict):
            raise ValueError(f"Flavor output item {index} was not an object.")

    metadata = {
        "clean_steps": clean_steps,
        "has_closed_array": has_closed_array,
        "candidate_length": len(candidate),
    }
    if cleaned != raw_text.strip():
        metadata["array_repair_attempted"] = True
    if candidate != cleaned:
        metadata["array_repair_attempted"] = True
        metadata["clean_steps"] = clean_steps + ["extract_first_json_array"]

    return payload, metadata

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


def write_report(path: Path, payload: dict[str, Any]) -> None:
    path.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def classify_failure_type(
    *,
    suspected_truncation: bool,
    parse_error: json.JSONDecodeError | None,
    failure_message: str,
) -> str:
    if suspected_truncation:
        return "truncated_output"
    if parse_error is not None:
        return "malformed_json"
    lower = failure_message.lower()
    if "task count mismatch" in lower:
        return "task_count_mismatch"
    if "json array start" in lower:
        return "missing_json_array"
    if "json array" in lower:
        return "invalid_json_array"
    return "unknown_failure"


def main() -> None:
    parser = argparse.ArgumentParser(description="Finalize flavored tasks with safe fallback diagnostics.")
    parser.add_argument("--input", default=str(EXTRACTED_PATH))
    parser.add_argument("--raw-flavor", default=str(FLAVOR_RAW_PATH))
    parser.add_argument("--out", default=str(OUTPUT_PATH))
    parser.add_argument("--report", default=str(REPORT_PATH))
    parser.add_argument(
        "--max-output-tokens",
        type=int,
        default=int(os.environ.get("QUESTFACTORY_FLAVOR_MAX_TOKENS", "0")) or None,
    )
    parser.add_argument("--near-cap-delta", type=int, default=NEAR_CAP_DELTA)
    args = parser.parse_args()

    extracted_path = Path(args.input)
    raw_flavor_path = Path(args.raw_flavor)
    output_path = Path(args.out)
    report_path = Path(args.report)

    extracted_tasks = load_json(extracted_path)
    if not isinstance(extracted_tasks, list):
        raise SystemExit("extracted_tasks_clean.json must contain a JSON array.")

    raw_flavor = raw_flavor_path.read_text(encoding="utf-8")
    expected_task_count = len(extracted_tasks)

    report: dict[str, Any] = {
        "flavor_max_tokens": args.max_output_tokens,
        "flavor_suspected_truncation": False,
        "flavor_truncation_reason": [],
        "flavor_failure_type": None,
        "flavor_fallback_used": False,
        "expected_flavored_task_count": expected_task_count,
        "parsed_flavored_task_count": None,
        "repair_attempted": False,
        "repair_steps": [],
        "raw_flavor_output_path": str(raw_flavor_path),
    }

    parse_error: json.JSONDecodeError | None = None
    failure_message = ""
    candidate = ""
    has_closed_array = False
    generation_tokens = extract_generation_tokens(raw_flavor)
    report["generation_tokens"] = generation_tokens

    try:
        flavored_tasks, metadata = extract_json_array(raw_flavor)
        report["repair_attempted"] = bool(metadata.get("array_repair_attempted"))
        report["repair_steps"] = metadata.get("clean_steps", [])
        has_closed_array = bool(metadata.get("has_closed_array"))
        report["parsed_flavored_task_count"] = len(flavored_tasks)
        cleaned, _ = strip_output_wrapper(raw_flavor)
        candidate, _ = extract_first_json_array(cleaned)

        if len(extracted_tasks) != len(flavored_tasks):
            raise ValueError(f"Task count mismatch: extracted={len(extracted_tasks)} flavored={len(flavored_tasks)}")

        finalized = [
            finalize_task(extracted, flavored, index)
            for index, (extracted, flavored) in enumerate(zip(extracted_tasks, flavored_tasks))
        ]

        output_path.write_text(
            json.dumps(finalized, indent=2, ensure_ascii=False) + "\n",
            encoding="utf-8",
        )

        suspected, reasons, generation_tokens = detect_truncation(
            raw_flavor,
            candidate,
            max_output_tokens=args.max_output_tokens,
            near_cap_delta=max(1, args.near_cap_delta),
            parse_error=None,
            expected_task_count=expected_task_count,
            parsed_task_count=len(flavored_tasks),
            has_closed_array=has_closed_array,
        )
        report["generation_tokens"] = generation_tokens
        report["flavor_suspected_truncation"] = suspected
        report["flavor_truncation_reason"] = reasons
        report["flavor_failure_type"] = None
        write_report(report_path, report)

        print("Finalized flavored tasks.")
        print(f"Task count: {len(finalized)}")
        print(f"Wrote: {output_path}")
        print("Preserved objectives/category/source/dates from Arbiter output.")
        return
    except json.JSONDecodeError as exc:
        parse_error = exc
        failure_message = f"JSON decode failed: {exc.msg} (line {exc.lineno} col {exc.colno})"
        try:
            cleaned, clean_steps = strip_output_wrapper(raw_flavor)
            report["repair_attempted"] = bool(clean_steps)
            report["repair_steps"] = clean_steps
            candidate, has_closed_array = extract_first_json_array(cleaned)
        except ValueError as candidate_error:
            failure_message = str(candidate_error)
            candidate = cleaned if "cleaned" in locals() else ""
            has_closed_array = False
    except ValueError as exc:
        failure_message = str(exc)
        try:
            cleaned, clean_steps = strip_output_wrapper(raw_flavor)
            report["repair_attempted"] = bool(clean_steps)
            report["repair_steps"] = clean_steps
            candidate, has_closed_array = extract_first_json_array(cleaned)
        except ValueError:
            candidate = cleaned if "cleaned" in locals() else ""
            has_closed_array = False

    suspected, reasons, generation_tokens = detect_truncation(
        raw_flavor,
        candidate,
        max_output_tokens=args.max_output_tokens,
        near_cap_delta=max(1, args.near_cap_delta),
        parse_error=parse_error,
        expected_task_count=expected_task_count,
        parsed_task_count=report.get("parsed_flavored_task_count"),
        has_closed_array=has_closed_array,
    )
    report["generation_tokens"] = generation_tokens
    report["flavor_suspected_truncation"] = suspected
    report["flavor_truncation_reason"] = reasons
    report["flavor_failure_type"] = classify_failure_type(
        suspected_truncation=suspected,
        parse_error=parse_error,
        failure_message=failure_message,
    )
    report["failure_detail"] = failure_message
    write_report(report_path, report)

    raise SystemExit(failure_message)


if __name__ == "__main__":
    main()
