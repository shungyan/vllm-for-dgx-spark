# Gemma 4 12B-it (QAT w4a16, compressed-tensors)

`docker compose -f models/gemma-4-12b/compose.yml up -d`. Served as `gemma-4-12b`.

- **Weights:** [google/gemma-4-12B-it-qat-w4a16-ct](https://huggingface.co/google/gemma-4-12B-it-qat-w4a16-ct),
  revision `1d2c2d7f`. 4-bit QAT, `pack-quantized` compressed-tensors format — vLLM reads
  `quant_method: compressed-tensors` from the checkpoint's `config.json`, so no
  `--quantization` flag is needed. 10.3 GB on disk.
- **Image:** `vllm/vllm-openai:nightly-fc6955592016cc3ab267446c9613936ef35e7823`, already on the
  Spark. Gemma 4 support landed in vLLM 0.23.0 (the 0.22.1 image this repo used for Qwen can't
  serve it). The pinned `v0.28.0-aarch64` tag was tried first but crashes at startup on this
  checkpoint — its `Gemma4UnifiedAudioFeatureExtractor` has no `fft_length`, which the audio
  profiling in `vllm/model_executor/models/gemma4_mm.py` (`get_dummy_mm_data`) reads. The pinned
  nightly, which is newer, passes that. Both tags are arm64 and already present locally.
- **Architecture:** `Gemma4UnifiedForConditionalGeneration` (model_type `gemma4_unified`), dense,
  13.0B parameters, encoder-free multimodal (text + images + audio).
- **Tool calling:** `--enable-auto-tool-choice --tool-call-parser gemma4` (the parser vLLM ships
  for Gemma 4). The checkpoint's `chat_template.jinja` renders the Gemma 4 tool protocol, so no
  `--chat-template` override is needed.
- **Reasoning:** `--reasoning-parser gemma4` so thoughts land in the `reasoning` field and stay
  out of `content`. Thinking is off by default in this model's template
  (`enable_thinking` defaults to `false`); pass `chat_template_kwargs: {"enable_thinking": true}`
  per request to turn it on.
- **Context:** 32,768 (`--max-model-len`). The model's native window is 262,144; a full-size KV
  cache on 121 GB of shared memory is not worth the risk of freezing the machine.
- **Memory:** `--gpu-memory-utilization 0.18` ≈ 22 GB of the 121 GB. Weights take roughly
  13 GB resident (10.3 GB 4-bit weights + BF16 `lm_head`/embeddings, which the quantization
  config excludes) plus ~9 GB headroom for the KV cache. The test service caps the share
  dynamically; 0.18 is the most it allowed on 2026-12-28.
- **Multimodal limit:** `{"image":2,"video":0}` — 2 images per request, no video.
- **Startup:** about 6 minutes to READY.
- **Tested 2026-12-28:** every check in `test_model.py` passed; 6.9 tokens/s for one request.

## Test results (2026-12-28)

`/spark/test-model check`, model `gemma-4-12b`, image
`vllm/vllm-openai:nightly-fc6955592016cc3ab267446c9613936ef35e7823`,
`--gpu-memory-utilization 0.17`:

| Check | Result |
|---|---|
| chat | PASS (1.6 s) |
| JSON | PASS (2.4 s) |
| image | PASS (2.8 s) |
| tool call | PASS (2.6 s) |
| 8 tool calls at once | PASS (3.9 s) |

Speed: **6.9 tokens/s**, one request, including prompt time. Reply to "hi":
"Hello! How can I help you today?" (10 tokens).

**Fix applied during the test:** the pinned `v0.28.0-aarch64` image crashed at startup
(`AttributeError: 'Gemma4UnifiedAudioFeatureExtractor' object has no attribute 'fft_length'`
in vLLM's Gemma 4 audio profiling); switching to the pinned nightly image fixed it. No other
fixes were needed.
