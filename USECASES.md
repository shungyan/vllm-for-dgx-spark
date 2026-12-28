# What the server is used for

A new model should be judged against these. `test_model.py` checks the basics of each.

| Use | Needs | Typical load |
|---|---|---|
| **Document OCR** | Full-size images, one per request; an answer that is valid JSON; up to 8,192 output tokens | 8 requests at once |
| **Vision agents** (reading diagrams) | Images and tool calling; a long system prompt repeated on every call | Several agents |
| **Desktop agent** | Tool calling, many steps in a row | 1 task |
| **Coding agent** (Turnstone) | Tool calling, streaming, long context (131,072 set today) | 1 or 2 chats |

Consequences for a config:

- Tool calling must be on: `--enable-auto-tool-choice` plus the right `--tool-call-parser`.
- Images must be allowed: at least one per request.
- Use a reasoning parser if the model thinks, so its thoughts stay out of the JSON answer.
- Clients ask for a model by name, so changing `--served-model-name` breaks them. Qwen3.8 also
  answers to `qwen3.6-27b` for this reason.
- Leave memory for everything else on the machine.
