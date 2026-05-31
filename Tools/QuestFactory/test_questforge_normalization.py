#!/usr/bin/env python3
"""Focused regression tests for QuestFactory due_time normalization."""

from __future__ import annotations

import unittest

from questforge_normalization import normalize_due_time


class NormalizeDueTimeTests(unittest.TestCase):
    def test_clears_due_time_when_matching_current_time_anchor(self) -> None:
        context = (
            "time is now 1612. gotta pick up Cami from my parents and then go home "
            "to get her ready for a party that starts at 1800."
        )
        value, reason = normalize_due_time("16:12", context)
        self.assertIsNone(value)
        self.assertIn("Current-time anchor", reason or "")

    def test_preserves_explicit_future_event_time(self) -> None:
        context = "go home to get her ready for a party that starts at 1800."
        value, reason = normalize_due_time("18:00", context)
        self.assertEqual(value, "18:00")
        self.assertIsNone(reason)

    def test_preserves_second_explicit_future_event_time(self) -> None:
        context = "get her ready for another one at 2000."
        value, reason = normalize_due_time("20:00", context)
        self.assertEqual(value, "20:00")
        self.assertIsNone(reason)

    def test_vague_phrase_without_specific_time_stays_unset(self) -> None:
        context = "finish working on coding later tonight."
        value, reason = normalize_due_time(None, context)
        self.assertIsNone(value)
        self.assertIsNone(reason)


if __name__ == "__main__":
    unittest.main()
