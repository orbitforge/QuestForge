#!/usr/bin/env python3
"""
Chunked extraction scaffold for QuestFactory.

This does not replace the current one-shot harness. It creates chunk input files
and a manifest so extraction can be run in smaller validated slices (3-5 tasks/call).
"""

from __future__ import annotations

import argparse
import json
import re
from pathlib import Path


def split_items(raw_text: str) -> list[str]:
    quest_header = re.compile(r"(?m)^Quest\s+\d+\s*:")
    matches = list(quest_header.finditer(raw_text))

    if matches:
        chunks: list[str] = []
        for index, match in enumerate(matches):
            start = match.start()
            end = matches[index + 1].start() if index + 1 < len(matches) else len(raw_text)
            piece = raw_text[start:end].strip()
            if piece:
                chunks.append(piece)
        if chunks:
            return chunks

    fallback = [part.strip() for part in re.split(r"\n\s*\n+", raw_text) if part.strip()]
    return fallback


def grouped(items: list[str], size: int) -> list[list[str]]:
    return [items[index : index + size] for index in range(0, len(items), size)]


def main() -> None:
    parser = argparse.ArgumentParser(description="Create chunk input files for extractor runs.")
    parser.add_argument("--input", default="raw_tasks.txt", help="Raw task input file.")
    parser.add_argument(
        "--items-per-chunk",
        type=int,
        default=4,
        help="Chunk size for extraction calls; recommended 3-5.",
    )
    parser.add_argument("--out-dir", default="chunked_extraction_plan", help="Output directory for chunk files.")
    args = parser.parse_args()

    if args.items_per_chunk < 3 or args.items_per_chunk > 5:
        raise SystemExit("--items-per-chunk must be between 3 and 5.")

    input_path = Path(args.input)
    out_dir = Path(args.out_dir)
    raw_text = input_path.read_text(encoding="utf-8")
    items = split_items(raw_text)
    if not items:
        raise SystemExit(f"No chunkable task items found in {input_path}.")

    out_dir.mkdir(parents=True, exist_ok=True)
    chunk_specs = grouped(items, args.items_per_chunk)

    manifest_chunks = []
    for index, item_group in enumerate(chunk_specs, start=1):
        chunk_text = "\n\n".join(item_group).strip() + "\n"
        file_name = f"raw_tasks_chunk_{index:02d}.txt"
        chunk_path = out_dir / file_name
        chunk_path.write_text(chunk_text, encoding="utf-8")
        manifest_chunks.append(
            {
                "chunk_index": index,
                "chunk_file": file_name,
                "item_count": len(item_group),
                "recommended_command": (
                    f"./run_quest_factory.sh --mode plain --extractor-max-tokens 6000 "
                    f"--chunk-items-per-call {args.items_per_chunk}"
                ),
            }
        )

    manifest = {
        "input_file": str(input_path),
        "items_per_chunk": args.items_per_chunk,
        "total_items": len(items),
        "total_chunks": len(manifest_chunks),
        "chunks": manifest_chunks,
        "merge_todo": (
            "Run each chunk, validate extracted_tasks_clean.json for that chunk, then merge validated chunk arrays "
            "before final questforge_factory.py assembly."
        ),
    }

    manifest_path = out_dir / "chunk_manifest.json"
    manifest_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    print(f"Wrote chunk plan: {manifest_path}")
    print(f"Chunk count: {len(manifest_chunks)}")
    print("Next: process chunks sequentially, validate each chunk, merge validated chunks, then assemble.")


if __name__ == "__main__":
    main()
