# Qwen3.6-27B (NVFP4)

`docker compose -f models/qwen3.6-27b/compose.yml up -d`. Uses the shared image and `serve.sh`.

The first model in this repo, replaced by Qwen3.8. Speeds are in [`BENCHMARKS.md`](BENCHMARKS.md).

**Not re-run since the move to this layout.** Compared with the original config, it uses the current
`serve.sh`, has tool calling turned on, and no longer starts by itself after a reboot.
