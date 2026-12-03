# Snapdragon Webcam Lab 0.9.3 — two synthetic round-trips

Date: 2026-12-02

## Setup

- Device: NX809J, Android 16 / API 36, app `0.9.3` (`versionCode=21`).
- PC: Windows, same local network as the phone.
- Source and receiver: synthetic H.264/MPEG-TS from `tools/pc_agent.ps1`; FFmpeg SRT listener on the PC.
- Command: `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\phone_synthetic_roundtrip.ps1 -PcAddress 'PC_PRIVATE_IPV4' -DurationSeconds 18 -TraceTimestamps`
- Two independent runs. No physical webcam, audio, phone screen capture, or firewall changes.

## Results

| Measure | Run 1 | Run 2 |
| --- | ---: | ---: |
| H.264 frames received on PC | 541 | 540 |
| Resolution | 1280×720 | 1280×720 |
| FFmpeg decoded PTS samples | 542 | 542 |
| Non-monotonic PTS samples | 0 | 0 |
| Android non-monotonic PTS drops | 0 | 0 |
| FFmpeg non-monotonic DTS warning | No | No |
| Round-trip checks | Passed | Passed |

Run 1 decoded FPS after the initial partial window ranged from 29.7 to 30.5. Its 11 local resource samples included 10 numeric CPU samples (4.3–6.1% of reported capacity across 8 processors), app PSS 86.4–153.2 MiB, available RAM 5857–6090 MiB, and thermal status `normal`.

Across 20 EGL timing windows in run 1, the ranges of per-window p50/p95/p99 were:

| Stage | p50 (ms) | p95 (ms) | p99 (ms) |
| --- | ---: | ---: | ---: |
| Texture update | 0.156–0.231 | 0.497–1.041 | 0.497–1.454 |
| Encoder submission | 0.170–0.630 | 0.721–1.294 | 0.721–2.261 |
| Preview submission | 0.144–0.646 | 0.909–6.640 | 1.086–6.640 |

These are wall-call timings, not pure GPU time or end-to-end latency. The preview submission had one 6.64 ms tail sample.

## Limits

The 0.9.3 round-trip was clean in both runs, but the guard skipped no frames. The DTS warning seen once with 0.9.2 did not recur, so these runs do not establish that the guard caused the clean output. The one-frame difference between runs is not enough to measure network loss without correlated counters. OBS recording, visual inspection of the preview, independent interruption/recovery, audio, end-to-end latency, and the physical EMEET S600L remain unverified. Windows did not expose the FFmpeg process exit code; the script verified process termination and clean final decode statistics instead. Raw logs remained under `%TEMP%\snapdragon-roundtrip-*` and are not committed.
