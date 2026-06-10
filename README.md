# vLLM for DGX Spark — Qwen3.6-27B (NVFP4)

Run **`Qwen/Qwen3.6-27B`** as an OpenAI-compatible API server with **vLLM** on an
**NVIDIA DGX Spark (GB10)**, quantized to **NVFP4** for the Blackwell tensor cores.
Ships with a one-command Docker setup that auto-restarts on boot.

- **Model:** `unsloth/Qwen3.6-27B-NVFP4` — multimodal (vision+text), hybrid
  linear/full-attention arch (`model_type: qwen3_5`), ~14 GB in 4-bit NVFP4.
- **Hardware:** NVIDIA GB10 (Grace-Blackwell, aarch64, compute `sm_121`),
  121 GB unified memory, CUDA 13.
- **Engine:** vLLM 0.22.1 with the FlashInfer NVFP4 GEMM kernel.
- **Packages:** managed by [`uv`](https://docs.astral.sh/uv/).

> Why NVFP4? It's ~2.2× faster single-stream than bf16 here (decode is
> memory-bandwidth-bound on the GB10) and fits comfortably in unified memory.
> See [`BENCHMARKS.md`](BENCHMARKS.md).

## Quick start (Docker — recommended)

Brings up the server with `restart: always`, so it comes back on every reboot.

```bash
docker compose up -d --build      # build + start in background
docker compose logs -f            # watch model load (downloads ~14 GB on first run)
docker compose ps                 # STATUS shows "healthy" when ready
```

Then call it:

```bash
curl http://localhost:8000/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{
    "model": "qwen3.6-27b",
    "messages": [{"role": "user", "content": "Explain a GPU in one sentence."}],
    "max_tokens": 256
  }'
```

The container bind-mounts your host Hugging Face cache so it reuses already
downloaded weights. Manage it with `docker compose restart | down | up -d`.

## Run on the host (without Docker)

```bash
uv sync           # creates .venv and installs vLLM + deps
./serve.sh        # launches `vllm serve` (downloads weights on first run)
```

Override defaults via env vars:

```bash
MODEL=unsloth/Qwen3.6-27B-NVFP4 MAX_LEN=32768 GPU_UTIL=0.5 PORT=8000 ./serve.sh
```

## Using the API

OpenAI-compatible — works with the `openai` SDK (`base_url="http://localhost:8000/v1"`).
Endpoints: `/v1/chat/completions`, `/v1/completions`, `/v1/models`, `/health`.

- **Python helper:** `uv run python test_request.py "your prompt"`
- **Streaming:** add `"stream": true` and use `curl -N` (server sends SSE chunks).
- **Multimodal:** pass an image as an `image_url` with a `data:image/...;base64,` URI.
- **Concurrency:** the engine does continuous batching — just send N requests in
  parallel to the *one* server and they're batched together (aggregate throughput
  scales; see benchmarks).

## Memory tuning (`GPU_UTIL`)

The GB10 has **unified memory** (GPU memory == system RAM), and vLLM pre-reserves
`gpu_memory_utilization × total` up front for weights + KV cache. The default here
is **`0.5`** (~60 GB), which leaves plenty of RAM for other workloads while keeping
~45 GB of KV cache. Raise it for more KV/concurrency, lower it to free more RAM:

| `GPU_UTIL` | vLLM reserves | KV cache |
|---|---|---|
| 0.85 | ~103 GB | huge |
| **0.5 (default)** | **~62 GB** | ~45 GB |
| 0.4 | ~48 GB | ~34 GB |

Set it in `docker-compose.yml` (`GPU_UTIL`) or via the env var to `serve.sh`.

## Benchmarks

NVFP4 on the GB10 (full tables in [`BENCHMARKS.md`](BENCHMARKS.md)):

| Metric | NVFP4 |
|---|---|
| Single-stream decode | ~9.5 tok/s (TTFT ~133 ms) |
| Aggregate @ 8 concurrent | ~70 tok/s |
| vs bf16 baseline | 2.2× faster |

## Repository layout

| File | Purpose |
|---|---|
| `serve.sh` | Launches `vllm serve` with GB10-tuned flags |
| `docker-compose.yml` | `restart: always` service, GPU passthrough, HF-cache mount |
| `Dockerfile` | CUDA 13 devel base + uv-managed Python + vLLM |
| `test_request.py` | Minimal POST client |
| `pyproject.toml` / `uv.lock` | Pinned dependencies |
| `BENCHMARKS.md` | Throughput measurements + method |

## Notes / gotchas on GB10

- The Docker image uses a **CUDA `devel`** base (`nvidia/cuda:13.0.1-devel`)
  because FlashInfer JIT-compiles the NVFP4 kernels and needs `nvcc`.
- The host venv must be built on **uv's managed Python** — the system `python3.12`
  lacks `Python.h`, which breaks Triton's JIT (`uv venv --python-preference only-managed`).
- `Qwen3.6-27B` is a brand-new hybrid arch; needs a recent vLLM that registers
  `Qwen3_5ForConditionalGeneration` (0.22.1 here does).
- It's a reasoning model — to suppress chain-of-thought in responses, pass
  `chat_template_kwargs={"enable_thinking": false}` or set `--reasoning-parser`.

## License

Code here is provided as-is. The model is under its own license (Apache-2.0 for
Qwen3.6-27B); review the model card before use.
