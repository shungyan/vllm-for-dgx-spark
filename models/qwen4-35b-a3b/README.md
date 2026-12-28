# Qwen4-35B-A3B (NVFP4)

`docker compose -f models/qwen4-35b-a3b/compose.yml up -d`. Served as `qwen4-35b-a3b`.

- **Image:** a pinned vLLM nightly. Support for this model came after v0.35.0.
- **Memory:** 0.60 leaves about 39 GB for the KV cache (measured), room for about 10 requests at the full 131,072 context.
- **Tool calling:** `--tool-call-parser qwen4`. Without it, agents get a 400 error.
- **Speculative decoding (MTP):** on, 3 tokens.
- **Startup:** about 9 minutes.
- **Tested 2026-12-28:** every check in `test_model.py` passed; about 28 tokens/s for one request.
