#!/usr/bin/env bash
# Save a read-only description of this machine to results/machine.md, for an
# agent that can't see the host. Changes nothing.
cd "$(dirname "$0")" && mkdir -p results
{
  echo "# Machine report, $(date '+%Y-%m-%d %H:%M %Z')"
  section() { printf '\n## %s\n```\n' "$1"; shift; "$@" 2>&1; echo '```'; }
  section "System" uname -mr
  section "GPU" nvidia-smi --query-gpu=name,driver_version,utilization.gpu --format=csv
  section "Memory (shared by CPU and GPU)" free -h
  section "Disk" df -h /
  section "Containers" docker ps -a --filter name=vllm --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}'
  section "vLLM images" sh -c "docker images --format '{{.Repository}}:{{.Tag}}  {{.Size}}' | grep -i vllm"
  section "Downloaded models" sh -c 'cd "${HF_CACHE_DIR:-$HOME/.cache/huggingface}/hub" && du -shL models--*/snapshots | sed "s#models--##; s#--#/#; s#/snapshots##"'
  section "Served now on port 8000" sh -c 'curl -s -m 5 localhost:8000/v1/models || echo nothing'
} > results/machine.md
echo "Wrote results/machine.md"
