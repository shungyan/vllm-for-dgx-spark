# vLLM for DGX Spark

Ready-to-run [vLLM](https://github.com/vllm-project/vllm) servers for several models on one
**NVIDIA DGX Spark (GB10)**: ARM64, 121 GB of memory shared by the CPU and GPU, CUDA 13.
Each model has its own folder. Every server speaks the OpenAI API on port 8000.

## Models

| Folder | Model | Weights | Context | Status |
|---|---|---|---|---|
| [`qwen3.8-27b`](models/qwen3.8-27b) (default) | Qwen3.8-27B, NVFP4 | 24 GB | 131,072 | Used |
| [`qwen4-35b-a3b`](models/qwen4-35b-a3b) | Qwen4-35B-A3B, NVFP4 | 44 GB | 131,072 | Used, passes `test_model.py` |
| [`nemochonk-nano-95b`](models/nemochonk-nano-95b) | NemoChonk-Nano-95B-A7B-Preview, MXFP4 | 59 GB | 32,768 | Used for OCR benchmarks |
| [`qwen3.6-27b`](models/qwen3.6-27b) | Qwen3.6-27B, NVFP4 | 25 GB | 32,768 | Older; not re-run since the move to this layout |
| [`gemma-4-12b`](models/gemma-4-12b) | Gemma 4 12B-it, QAT w4a16 (compressed-tensors) | 10 GB | 32,768 | Tested 2026-12-28, all checks pass |

[`USECASES.md`](USECASES.md) lists what the servers are used for and what each use needs.

## Run a model

```bash
docker compose up -d                                       # the default, Qwen3.8-27B
docker compose -f models/qwen4-35b-a3b/compose.yml up -d   # any other model
docker logs -f <container>                                 # loading can take 10 minutes
python3 test_model.py                                      # check it
```

**Run one model at a time.** Memory is shared with the system, and the Spark can freeze when it
runs out. All the folders use the same Compose project (`vllm`), so starting one model this way
replaces another that was started this way.

Paths default to this machine. Set `HF_CACHE_DIR` (Hugging Face cache) and `VLLM_CACHE_DIR`
(compiled kernels) to use your own. Most models run offline, so download the weights first.

## Test a model without losing the current one

```bash
./swap-test.sh <model>
```

It stops the server on port 8000, starts the new model, runs `test_model.py`, saves everything in
`results/`, then restarts the old server whether the test passed or not. It can't restore the old
server after a reboot, a power cut or `kill -9`.

This matters when the agent writing the config is itself running on the current model: the agent
prepares the files, a person runs the swap, and the agent reads `results/` afterwards.

`./machine-report.sh` writes `results/machine.md`, a snapshot of memory, containers, images and
downloaded models for an agent that can't see the host.

## Add a model

1. Create `models/<name>/compose.yml` with **one service called `vllm`**, `name: vllm` at the top,
   port `8000:8000`, `restart: "no"`, and a `container_name` of `vllm-<name>`.
2. Pin the image tag and the model revision.
3. Set the tool-call and reasoning parsers. Agents can't work without `--enable-auto-tool-choice`
   and `--tool-call-parser`.
4. Keep `--gpu-memory-utilization` as low as the uses need. It is a share of all 121 GB.
5. Write `models/<name>/README.md`: where each setting came from, and what has and hasn't been tested.
6. Run `./swap-test.sh <name>`, then add the model to the table above.

## Files

| File | Purpose |
|---|---|
| `models/<name>/` | One model: `compose.yml`, `README.md` and anything it needs |
| `docker-compose.yml` | Points at the default model |
| `Dockerfile`, `serve.sh`, `pyproject.toml`, `uv.lock` | The vLLM 0.22.1 image shared by Qwen3.6 and Qwen3.8 |
| `test_model.py` | Chat, JSON, image, tool-calling and speed checks |
| `test_request.py` | Send one prompt |
| `swap-test.sh`, `machine-report.sh` | See above |

The code is provided as-is. Each model has its own license; check its model card.
