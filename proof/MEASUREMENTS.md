# Local verification measurements

One x86-64 Linux run with Lean 4.37.1 and Blood 0.0.26 from the locked
Nix shell, on the working tree based on 60598c3. These observations are
neither complexity guarantees nor release thresholds. The host was shared.

- A fresh copy of the proof sources without Lake artifacts took 11.152 s
  for `lake build`, including native compilation, linking and audit. The
  largest child high-water mark was 1,073,140 KiB. Nix provisioning was
  excluded.
- `just verify` compared 17,265 requests with zero mismatches in 1.280 s
  (13,483 cases/s including generation, both programs and comparison).
  The stream had 3,834 proved, 13,383 refuted, 45 invalid and 3 unknown
  results. There were 2 Diamond inputs, 101 regressions, 16,384 exhaustive
  cases, 512 random and permuted cases, 4 merge snapshots, 256 concurrent
  snapshots and 6 additional graph shapes.
- `just proof-benchmark` ran each shape and size once in a fresh process
  for each implementation. All 23 pairs agreed. Time includes process
  startup, JSON input and output, validation and traversal. The driver
  prepares the files before timing and checks the output afterwards.
  Linux `wait4` reports child peak RSS in KiB. It includes the pre-exec
  Python process image, which can set a floor for small Blood processes.
  The two programs have different JSON and diagnostic overheads.

| Shape | Vertices | Edges | Files changed | Lean ms | Lean KiB | Blood ms | Blood KiB |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| chain | 10 | 9 | 1 | 49.069 | 85952 | 0.861 | 18256 |
| chain | 100 | 99 | 1 | 34.086 | 85452 | 1.271 | 18256 |
| chain | 1000 | 999 | 1 | 36.900 | 88736 | 1.678 | 18768 |
| chain | 10000 | 9999 | 1 | 70.892 | 103268 | 11.228 | 24584 |
| diamonds | 10 | 12 | 1 | 35.934 | 85864 | 0.890 | 26504 |
| diamonds | 100 | 132 | 1 | 37.602 | 85808 | 0.991 | 26504 |
| diamonds | 1000 | 1332 | 1 | 39.533 | 87984 | 2.120 | 26504 |
| diamonds | 10000 | 13332 | 1 | 78.957 | 100728 | 11.511 | 26504 |
| wide | 10 | 9 | 1 | 40.388 | 86116 | 1.271 | 26504 |
| wide | 100 | 99 | 1 | 41.345 | 86672 | 1.072 | 26504 |
| wide | 1000 | 999 | 1 | 44.346 | 88004 | 1.794 | 26504 |
| wide | 10000 | 9999 | 1 | 75.228 | 100844 | 10.546 | 26504 |
| sparse | 10 | 24 | 1 | 45.943 | 86604 | 1.050 | 26504 |
| sparse | 100 | 294 | 1 | 39.589 | 86540 | 1.241 | 26504 |
| sparse | 1000 | 2994 | 1 | 49.393 | 90116 | 5.696 | 26504 |
| sparse | 10000 | 29994 | 1 | 104.937 | 102072 | 13.549 | 26504 |
| components | 10 | 9 | 1 | 41.435 | 85640 | 0.999 | 26504 |
| components | 100 | 90 | 5 | 42.710 | 85832 | 1.208 | 26504 |
| components | 1000 | 900 | 50 | 43.373 | 85908 | 2.152 | 26504 |
| components | 10000 | 9000 | 500 | 97.297 | 97932 | 10.551 | 26504 |
| dense | 10 | 45 | 1 | 39.106 | 85916 | 1.025 | 26504 |
| dense | 100 | 4950 | 1 | 39.758 | 87940 | 1.399 | 26504 |
| dense | 400 | 79800 | 1 | 82.764 | 101152 | 7.399 | 26504 |
