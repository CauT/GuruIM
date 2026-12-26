#!/usr/bin/env python3
"""Build an adaptive keyboard touch profile from exported GURU corrections CSV."""

from __future__ import annotations

import argparse
import csv
import datetime as dt
import hashlib
import json
import math
import os
import re
import sys
from collections import Counter, defaultdict
from dataclasses import dataclass, field
from typing import Any


@dataclass
class KeyAggregate:
  key: str
  label: str
  row: int
  column: int
  positive: int = 0
  negative: int = 0
  outside: int = 0
  negative_points: list[tuple[float, float]] = field(default_factory=list)


def normalize_keyboard_type(raw: str) -> str:
  text = (raw or "").strip()
  lowered = text.lower()
  if lowered.startswith("chinese("):
    if "uppercased" in lowered:
      return "chinese_uppercased"
    if "capslocked" in lowered:
      return "chinese_capslocked"
    return "chinese_lowercased"
  normalized = re.sub(r"[^A-Za-z0-9]+", "_", text).strip("_")
  return normalized or "unknown"


def normalize_key(raw: Any) -> str:
  return str(raw or "").lower()


def parse_operation_trace(raw: str) -> list[str]:
  return [part.strip() for part in (raw or "").split("|") if part.strip()]


def trace_text(trace_line: str) -> str | None:
  if ":" not in trace_line:
    return None
  return trace_line.split(":", 1)[1].lower()


def removed_characters(previous: str, current: str) -> list[str]:
  previous_chars = list(previous)
  current_chars = list(current)
  if previous_chars == current_chars:
    return []

  shared_prefix = 0
  for left, right in zip(previous_chars, current_chars):
    if left != right:
      break
    shared_prefix += 1

  shared_suffix = 0
  while (
    len(previous_chars) - shared_suffix > shared_prefix
    and len(current_chars) - shared_suffix > shared_prefix
    and previous_chars[len(previous_chars) - 1 - shared_suffix]
    == current_chars[len(current_chars) - 1 - shared_suffix]
  ):
    shared_suffix += 1

  removed_start = shared_prefix
  removed_end = max(removed_start, len(previous_chars) - shared_suffix)
  return previous_chars[removed_start:removed_end]


def deleted_keys_from_trace(raw: str) -> list[str]:
  texts = [text for text in (trace_text(item) for item in parse_operation_trace(raw)) if text is not None]
  deleted: list[str] = []
  for previous, current in zip(texts, texts[1:]):
    if len(current) >= len(previous):
      continue
    deleted.extend(
      char for char in removed_characters(previous, current)
      if len(char) == 1 and not char.isspace()
    )
  return deleted


def parse_taps(raw: str) -> list[dict[str, Any]]:
  if not raw:
    return []
  try:
    value = json.loads(raw)
  except json.JSONDecodeError:
    return []
  if not isinstance(value, list):
    return []
  return [item for item in value if isinstance(item, dict)]


def is_character_tap(tap: dict[str, Any]) -> bool:
  key = str(tap.get("key", ""))
  if len(key) != 1 or key.isspace():
    return False
  action = str(tap.get("action", ""))
  return action.startswith(("character(", "symbol(", "chineseNineGrid("))


def finite_float(value: Any) -> float | None:
  try:
    number = float(value)
  except (TypeError, ValueError):
    return None
  if not math.isfinite(number):
    return None
  return number


def quantile(values: list[float], fraction: float) -> float:
  if not values:
    return 0.0
  ordered = sorted(values)
  if len(ordered) == 1:
    return ordered[0]
  position = (len(ordered) - 1) * fraction
  lower = math.floor(position)
  upper = math.ceil(position)
  if lower == upper:
    return ordered[lower]
  lower_weight = upper - position
  upper_weight = position - lower
  return ordered[lower] * lower_weight + ordered[upper] * upper_weight


def closest_edge(x: float, y: float) -> str:
  if x < 0:
    return "left"
  if x > 1:
    return "right"
  if y < 0:
    return "top"
  if y > 1:
    return "bottom"
  distances = {
    "left": x,
    "right": 1 - x,
    "top": y,
    "bottom": 1 - y,
  }
  return min(distances.items(), key=lambda item: item[1])[0]


def relax_to_min_area(left: float, top: float, right: float, bottom: float, min_area: float) -> tuple[float, float, float, float]:
  for _ in range(12):
    if max(0.0, right - left) * max(0.0, bottom - top) >= min_area:
      break
    left *= 0.75
    top *= 0.75
    right = 1 - (1 - right) * 0.75
    bottom = 1 - (1 - bottom) * 0.75
  return left, top, right, bottom


def build_polygon(
  points: list[tuple[float, float]],
  min_edge_samples: int,
  margin: float,
  max_x_shrink: float,
  max_y_shrink: float,
  min_area: float,
) -> tuple[list[dict[str, float]], bool]:
  edge_points: dict[str, list[tuple[float, float]]] = defaultdict(list)
  outside_seen = False
  for x, y in points:
    edge_points[closest_edge(x, y)].append((x, y))
    outside_seen = outside_seen or x < 0 or x > 1 or y < 0 or y > 1

  left = 0.0
  top = 0.0
  right = 1.0
  bottom = 1.0
  changed = outside_seen

  if len(edge_points["left"]) >= min_edge_samples:
    xs = [x for x, _ in edge_points["left"] if x >= 0]
    if xs:
      candidate = min(max(quantile(xs, 0.80) + margin, 0.0), max_x_shrink)
      if candidate >= 0.04:
        left = max(left, candidate)
        changed = True

  if len(edge_points["right"]) >= min_edge_samples:
    xs = [x for x, _ in edge_points["right"] if x <= 1]
    if xs:
      candidate = max(min(quantile(xs, 0.20) - margin, 1.0), 1 - max_x_shrink)
      if candidate <= 0.96:
        right = min(right, candidate)
        changed = True

  if len(edge_points["top"]) >= min_edge_samples:
    ys = [y for _, y in edge_points["top"] if y >= 0]
    if ys:
      candidate = min(max(quantile(ys, 0.80) + margin, 0.0), max_y_shrink)
      if candidate >= 0.04:
        top = max(top, candidate)
        changed = True

  if len(edge_points["bottom"]) >= min_edge_samples:
    ys = [y for _, y in edge_points["bottom"] if y <= 1]
    if ys:
      candidate = max(min(quantile(ys, 0.20) - margin, 1.0), 1 - max_y_shrink)
      if candidate <= 0.96:
        bottom = min(bottom, candidate)
        changed = True

  left, top, right, bottom = relax_to_min_area(left, top, right, bottom, min_area)
  polygon = [
    {"x": round(left, 6), "y": round(top, 6)},
    {"x": round(right, 6), "y": round(top, 6)},
    {"x": round(right, 6), "y": round(bottom, 6)},
    {"x": round(left, 6), "y": round(bottom, 6)},
  ]
  return polygon, changed


def collect(csv_path: str) -> tuple[dict[str, dict[tuple[str, int, int], KeyAggregate]], Counter, dict[str, int]]:
  by_keyboard: dict[str, dict[tuple[str, int, int], KeyAggregate]] = defaultdict(dict)
  keyboard_counts: Counter = Counter()
  stats = {
    "records": 0,
    "recordsWithTaps": 0,
    "characterTaps": 0,
    "negativeTaps": 0,
  }

  with open(csv_path, "r", encoding="utf-8-sig", newline="") as handle:
    reader = csv.DictReader(handle)
    for row in reader:
      stats["records"] += 1
      keyboard_type = normalize_keyboard_type(row.get("keyboard_type", ""))
      keyboard_counts[keyboard_type] += 1

      taps = parse_taps(row.get("key_tap_trace", ""))
      if taps:
        stats["recordsWithTaps"] += 1
      character_taps = [tap for tap in taps if is_character_tap(tap)]
      stats["characterTaps"] += len(character_taps)

      deleted_counts = Counter(normalize_key(key) for key in deleted_keys_from_trace(row.get("operation_trace", "")))
      negative_indices: set[int] = set()
      for index, tap in enumerate(character_taps):
        key = normalize_key(tap.get("key"))
        if deleted_counts[key] <= 0:
          continue
        deleted_counts[key] -= 1
        negative_indices.add(index)

      keyboard_groups = by_keyboard[keyboard_type]
      for index, tap in enumerate(character_taps):
        key = normalize_key(tap.get("key"))
        row_index = int(tap.get("row", -1))
        column = int(tap.get("column", -1))
        width = finite_float(tap.get("keyRectWidth"))
        height = finite_float(tap.get("keyRectHeight"))
        x = finite_float(tap.get("normalizedX"))
        y = finite_float(tap.get("normalizedY"))
        if width is None or height is None or width <= 0 or height <= 0 or x is None or y is None:
          continue

        group_key = (key, row_index, column)
        aggregate = keyboard_groups.get(group_key)
        if aggregate is None:
          aggregate = KeyAggregate(
            key=key,
            label=str(tap.get("label", key)),
            row=row_index,
            column=column,
          )
          keyboard_groups[group_key] = aggregate

        if index in negative_indices:
          stats["negativeTaps"] += 1
          aggregate.negative += 1
          aggregate.negative_points.append((x, y))
          if x < 0 or x > 1 or y < 0 or y > 1:
            aggregate.outside += 1
        else:
          aggregate.positive += 1

  return by_keyboard, keyboard_counts, stats


def build_profile(args: argparse.Namespace) -> dict[str, Any]:
  by_keyboard, keyboard_counts, stats = collect(args.csv_path)
  if not keyboard_counts:
    raise SystemExit("No rows found in corrections CSV")

  keyboard_type = args.keyboard_type or keyboard_counts.most_common(1)[0][0]
  groups = by_keyboard.get(keyboard_type, {})
  keys: list[dict[str, Any]] = []

  for aggregate in sorted(groups.values(), key=lambda item: (item.row, item.column, item.key)):
    if aggregate.negative < args.min_negative and aggregate.outside < args.min_outside:
      continue

    polygon, changed = build_polygon(
      aggregate.negative_points,
      min_edge_samples=args.min_edge_samples,
      margin=args.margin,
      max_x_shrink=args.max_x_shrink,
      max_y_shrink=args.max_y_shrink,
      min_area=args.min_area,
    )
    if not changed:
      continue

    signal = aggregate.negative + aggregate.outside * 0.5
    confidence = min(1.0, signal / max(float(args.min_negative * 5), 1.0))
    keys.append({
      "key": aggregate.key,
      "row": aggregate.row,
      "column": aggregate.column,
      "samples": {
        "positive": aggregate.positive,
        "negative": aggregate.negative,
        "outside": aggregate.outside,
      },
      "confidence": round(confidence, 4),
      "polygon": polygon,
    })

  layout_material = json.dumps(
    [{"key": item.key, "row": item.row, "column": item.column} for item in sorted(groups.values(), key=lambda item: (item.row, item.column, item.key))],
    sort_keys=True,
    separators=(",", ":"),
  )
  layout_signature = hashlib.sha256(layout_material.encode("utf-8")).hexdigest()[:16]

  return {
    "version": 1,
    "keyboardType": keyboard_type,
    "layoutSignature": layout_signature,
    "generatedAt": dt.datetime.now(dt.timezone.utc).isoformat().replace("+00:00", "Z"),
    "keys": keys,
    "source": {
      "csv": os.path.abspath(args.csv_path),
      "records": stats["records"],
      "recordsWithTaps": stats["recordsWithTaps"],
      "characterTaps": stats["characterTaps"],
      "negativeTaps": stats["negativeTaps"],
      "keyboardCounts": dict(keyboard_counts),
      "note": "Runtime gate HamsterConstants.isAdaptiveTouchPolygonsEnabled remains false until profile replay is accepted.",
    },
  }


def parse_args(argv: list[str]) -> argparse.Namespace:
  parser = argparse.ArgumentParser(description=__doc__)
  parser.add_argument("csv_path", help="Path to exported GURU-Corrections.csv")
  parser.add_argument("--output", "-o", help="Write profile JSON to this path instead of stdout")
  parser.add_argument("--keyboard-type", help="Normalized keyboard type, for example chinese_lowercased")
  parser.add_argument("--min-negative", type=int, default=3, help="Minimum inferred wrong taps before a key can be adjusted")
  parser.add_argument("--min-outside", type=int, default=2, help="Minimum outside-rect wrong taps before emitting a default restrictive polygon")
  parser.add_argument("--min-edge-samples", type=int, default=2, help="Minimum wrong taps on one edge before shrinking that edge")
  parser.add_argument("--margin", type=float, default=0.03, help="Normalized safety margin added inside a shrunk edge")
  parser.add_argument("--max-x-shrink", type=float, default=0.22, help="Maximum normalized horizontal shrink per edge")
  parser.add_argument("--max-y-shrink", type=float, default=0.20, help="Maximum normalized vertical shrink per edge")
  parser.add_argument("--min-area", type=float, default=0.70, help="Minimum retained normalized key area")
  return parser.parse_args(argv)


def main(argv: list[str]) -> int:
  args = parse_args(argv)
  profile = build_profile(args)
  output = json.dumps(profile, ensure_ascii=False, indent=2, sort_keys=False)
  if args.output:
    directory = os.path.dirname(os.path.abspath(args.output))
    if directory:
      os.makedirs(directory, exist_ok=True)
    with open(args.output, "w", encoding="utf-8") as handle:
      handle.write(output)
      handle.write("\n")
  else:
    print(output)
  return 0


if __name__ == "__main__":
  raise SystemExit(main(sys.argv[1:]))
