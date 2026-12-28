# NemoChonk-Nano-95B-A7B-Preview (MXFP4)

`docker compose -f models/nemochonk-nano-95b/compose.yml up -d`

- **Memory:** 0.85, because the weights alone are 59 GB. Close other heavy programs first.
- **Context:** 32,768, to fit beside the weights.
- **Thinking:** its tokenizer rejects `chat_template_kwargs`. Send `reasoning_effort` instead.
- **Speculative decoding (MTP):** on, 3 tokens.
- **Tested:** used for OCR benchmarks in December 2026. `test_model.py` has not been run on it.

## Building the image

It needs Mistral's vLLM fork, built for the Spark's GPU. The last step sends the Spark's GPU
(compute capability 12.1) down the fork's generic MXFP4 path, since its faster kernels don't support it.
These are the original build files, but the three commands haven't been re-run from this folder.

```bash
cd models/nemochonk-nano-95b/image
git clone https://github.com/mistral/Mistral5-NemoChonk-Preview.git fork
git -C fork checkout 16916ca8d880553d3fa46e40715654c1b6d2f2c3
docker build -f Dockerfile.base  -t vllm-nemochonk:sm121-base .
docker build -f Dockerfile.rt    -t vllm-nemochonk:sm121-rt .
docker build -f Dockerfile.sm121 -t vllm-nemochonk:sm121 .
```
