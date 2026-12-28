# Qwen3.8-27B (NVFP4), the default

`docker compose up -d` from the repo root. Uses the shared image and `serve.sh`.

- **Names:** `qwen3.8-27b`, and `qwen3.6-27b` for older clients.
- **Memory:** `GPU_UTIL` 0.60 leaves about 40 GB for the KV cache (measured), room for about 8 requests at the full 131,072 context.
- **Speculative decoding (MTP):** on, 3 tokens.
- **Prefix caching:** off. On vLLM 0.22.1 it dropped tool definitions when requests overlapped. `test_model.py` runs 8 tool calls at once to catch this.
- **Restarts by itself** after a reboot, unless it was stopped by hand.

## Known gap: the lm_head patch

vLLM 0.22.1 can't load this checkpoint as published, because its `lm_head` is quantized to FP8. The
pinned revision was patched in the local Hugging Face cache with `patch_lmhead_bf16.py`, **which is
missing from this repo**. A fresh download will fail to load until that script is recovered or rewritten.
