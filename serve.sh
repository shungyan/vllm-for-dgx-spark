#!/usr/bin/env bash
# Launch the vLLM OpenAI-compatible API server for Qwen/Qwen3.6-27B.
#
# Once running, POST to:  http://localhost:8000/v1/chat/completions
# (OpenAI-compatible).  See test_request.py / the curl example in README.md.
set -euo pipefail

cd "$(dirname "$0")"

# --- tunables (override via env) ---------------------------------------------
# NVFP4 4-bit (compressed-tensors) — ~14GB, Blackwell tensor-core accelerated.
# vLLM auto-detects the quant from the checkpoint's config.json.
MODEL="${MODEL:-unsloth/Qwen3.6-27B-NVFP4}"
SERVED_NAME="${SERVED_NAME:-qwen3.6-27b}"   # the "model" string you pass in POST bodies
HOST="${HOST:-0.0.0.0}"
PORT="${PORT:-8000}"
# Native ctx is 262144; that needs a huge KV cache. Start at 32768; raise if needed.
MAX_LEN="${MAX_LEN:-32768}"
# GB10 has UNIFIED memory shared with the OS, so don't grab everything.
GPU_UTIL="${GPU_UTIL:-0.85}"
API_KEY="${VLLM_API_KEY:-}"                  # optional bearer token; empty = open

# HF hub 1.x uses hf-xet for fast parallel downloads automatically.

args=(
  --model "$MODEL"
  --served-model-name "$SERVED_NAME"
  --host "$HOST"
  --port "$PORT"
  --max-model-len "$MAX_LEN"
  --gpu-memory-utilization "$GPU_UTIL"
  --dtype bfloat16
)

# Cap images per request so the multimodal preprocessor doesn't over-allocate.
args+=(--limit-mm-per-prompt '{"image":4,"video":0}')

[ -n "$API_KEY" ] && args+=(--api-key "$API_KEY")

echo "Starting vLLM: model=$MODEL served-as=$SERVED_NAME  http://$HOST:$PORT"
# Host: `uv run vllm`. In the container the venv is on PATH, so VLLM_LAUNCHER=vllm.
exec ${VLLM_LAUNCHER:-uv run vllm} serve "${args[@]}" "$@"
