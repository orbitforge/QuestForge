#!/usr/bin/env python3
"""Shared normalization rules for QuestFactory pipeline stages."""

from __future__ import annotations

import re
from datetime import date, datetime, timedelta
from typing import Any


ALLOWED_CATEGORIES = {
    "HomeOps",
    "FamilyOps",
    "ClinicOps",
    "ShopForgeOps",
    "QuestForgeOps",
    "MetaOps",
    "GeneralOps",
}

CATEGORY_ALIASES = {
    "home": "HomeOps",
    "household": "HomeOps",
    "householdops": "HomeOps",
    "personal": "HomeOps",
    "personalops": "HomeOps",
    "selfcare": "HomeOps",
    "selfcareops": "HomeOps",
    "family": "FamilyOps",
    "familyops": "FamilyOps",
    "clinic": "ClinicOps",
    "clinicops": "ClinicOps",
    "shop": "ShopForgeOps",
    "shopforge": "ShopForgeOps",
    "shopforgeops": "ShopForgeOps",
    "questforge": "QuestForgeOps",
    "questforgeops": "QuestForgeOps",
    "meta": "MetaOps",
    "metaops": "MetaOps",
    "general": "GeneralOps",
    "generalops": "GeneralOps",
}

NATURAL_DATE_WORDS = {"today", "tonight", "tomorrow", "morning", "evening", "later"}
CURRENT_TIME_ANCHOR_RE = re.compile(r"\b(?:time is now|it is|current time is)\s+(\d{3,4}|\d{1,2}:\d{2})\b")


def normalize_category(value: Any) -> tuple[str, str | None]:
    """Return an allowed QuestForge category plus an optional correction reason."""

    raw = str(value or "").strip()
    if raw in ALLOWED_CATEGORIES:
        return raw, None

    key = re.sub(r"[^a-z0-9]+", "", raw.lower())
    normalized = CATEGORY_ALIASES.get(key)
    if normalized:
        return normalized, f"Unsupported category {raw!r} mapped to {normalized}."

    return "GeneralOps", f"Unsupported category {raw!r} mapped to GeneralOps."


def is_valid_date_string(value: Any) -> bool:
    if not isinstance(value, str):
        return False
    try:
        datetime.strptime(value, "%Y-%m-%d")
    except ValueError:
        return False
    return True


def is_valid_time_string(value: Any) -> bool:
    if not isinstance(value, str):
        return False
    try:
        datetime.strptime(value, "%H:%M")
    except ValueError:
        return False
    return True


def normalize_due_date(value: Any, context_text: str, today: date) -> tuple[str | None, str | None]:
    """Normalize an extracted due date without inventing unrelated calendar dates."""

    raw = value if value is None else str(value).strip()
    context = context_text.lower()
    tomorrow = today + timedelta(days=1)

    if not raw:
        if "tomorrow" in context:
            return tomorrow.isoformat(), "Source text says tomorrow; anchored relative date using today."
        return None, None

    raw_lower = str(raw).lower()

    if "tomorrow" in context or raw_lower == "tomorrow":
        return tomorrow.isoformat(), "Relative due date tomorrow resolved using today."

    if "tonight" in context or raw_lower == "tonight":
        return None, "Tonight is not a safe standalone due_date; kept date unset."

    if any(word == raw_lower for word in NATURAL_DATE_WORDS):
        return None, f"Natural-language due date {raw!r} was not specific enough."

    if is_valid_date_string(raw):
        parsed = date.fromisoformat(raw)
        if parsed < today and raw not in context:
            return None, "Past due date was not present in source text."
        return raw, None

    return None, f"Invalid due date {raw!r} was not emitted."


def normalize_due_time(value: Any, context_text: str) -> tuple[str | None, str | None]:
    """Normalize an extracted due time to HH:MM or null."""

    raw = value if value is None else str(value).strip()
    if not raw:
        return None, None

    if is_valid_time_string(raw):
        for match in CURRENT_TIME_ANCHOR_RE.finditer(context_text.lower()):
            anchor_raw = match.group(1).strip()
            if ":" in anchor_raw:
                hour, minute = anchor_raw.split(":", 1)
            elif len(anchor_raw) == 3:
                hour, minute = anchor_raw[0], anchor_raw[1:]
            else:
                hour, minute = anchor_raw[:2], anchor_raw[2:]

            try:
                anchor_hhmm = f"{int(hour):02d}:{int(minute):02d}"
            except ValueError:
                continue

            if anchor_hhmm == raw:
                return None, "Current-time anchor was misread as due_time; due_time cleared."
        return raw, None

    return None, f"Due time {raw!r} is not a specific HH:MM time."
