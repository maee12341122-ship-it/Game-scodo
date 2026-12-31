# Generated stage-pack audit

Run the deterministic generators and inspect the data actually emitted to the public stage payloads:

\`\`\`bash
dart run tool/stage_pack_audit.dart
dart run tool/stage_pack_audit.dart --json=build/stage-pack-audit.json
dart run tool/stage_pack_audit.dart --strict-difficulty
\`\`\`

The audit covers all twelve generators (500 stages each). It checks stage-number coverage, non-empty and unique stage IDs, unique seeds, JSON-serializable non-empty public payloads, duplicate public payloads, answer/solution field names in public payloads, and the count for each difficulty tier.

Difficulty distribution mismatches are reported as warnings by default so the diagnostic artifact is still produced. Use \`--strict-difficulty\` to make those warnings fail the command. Structural errors always return a non-zero exit code.

## Current source-data findings

The current published content versions in Supabase have these generated-pack difficulty distributions:

| Game | Beginner | Easy | Medium | Advanced | Expert |
|---|---:|---:|---:|---:|---:|
| Battleships | 60 | 84 | 112 | 144 | 100 |
| Laser Lab | 26 | 82 | 170 | 222 | 0 |
| Tangram | 167 | 0 | 167 | 0 | 166 |

The other nine games have 100 generated stages in each difficulty tier. The original starter stage for each game is additional to the 500 generated stages. The retired Futoshiki v2 pack is retained for version history and is not part of the current v3 distribution.

The audit does not relabel stages to force a balanced chart. A stage's difficulty must be supported by the mechanics and a real difficulty analysis. It also does not claim that unique JSON payloads equal meaningful puzzle variety: a pack can contain distinct layouts built from the same narrow mechanic. Tangram's generated levels, for example, retain a square target silhouette; the current Battleships pack is based on a single length-two ship; and the Laser Lab pack is based on single-mirror puzzles.

Engine-specific generator tests remain responsible for testing the supplied solutions against the relevant game engine. This audit checks pack structure and public-payload hygiene; it is not a replacement for solver benchmarks, editorial review, device testing, or Supabase integration tests.

The GitHub Actions workflow saves the JSON output as the \`mind-orbit-stage-pack-audit\` artifact. This is a diagnostic report only; it does not modify Supabase rows, migration history, stage IDs, or published content.
