#!/usr/bin/env bash
# Test one model, then bring back whatever was running before.
#
#   ./swap-test.sh <model>        e.g. ./swap-test.sh gemma4-31b
#
# Stops the server on port 8000, starts models/<model>/compose.yml, runs
# test_model.py against it, saves logs to results/, and restarts the old server
# on success, failure, timeout or Ctrl+C. It can't restore after a power cut,
# a reboot or `kill -9`: then run `docker start <old container>` yourself.
#
# Settings (environment): START_TIMEOUT=1500  seconds to wait for the new model
#                         MIN_FREE_GB=90      free memory needed before starting it
#                         PANIC_FREE_GB=4     stop the test if free memory drops below
set -uo pipefail
cd "$(dirname "$0")"

START_TIMEOUT="${START_TIMEOUT:-1500}"
MIN_FREE_GB="${MIN_FREE_GB:-90}"
PANIC_FREE_GB="${PANIC_FREE_GB:-4}"
POLL="${POLL:-5}"
URL="http://localhost:8000"
TEST_NAME="vllm-swap-test"

die() { echo "ERROR: $*" >&2; exit 2; }
free_gb() { awk '/^MemAvailable/ {print int($2 / 1048576)}' "${MEMINFO:-/proc/meminfo}"; }

[ $# -eq 1 ] || die "usage: ./swap-test.sh <model>   (one of: $(ls models | tr '\n' ' '))"
model="$1"
[[ "$model" =~ ^[A-Za-z0-9._-]+$ ]] || die "bad model name"
file="models/$model/compose.yml"
[ -f "$file" ] || die "$file not found"

exec 9>"${TMPDIR:-/tmp}/vllm-swap-test.lock"
flock -n 9 || die "another swap test is running"

out="results/$model-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$out"

# Same model file, but its own name and no auto-restart, so the old container is never replaced.
override="$out/override.yml"
printf 'services:\n  vllm:\n    container_name: %s\n    restart: "no"\n' "$TEST_NAME" > "$override"
compose() { docker compose -p "$TEST_NAME" -f "$file" -f "$override" "$@"; }

[ "$(compose config --services)" = "vllm" ] || die "$file must define exactly one service, called vllm"
compose config > "$out/config.yml" || die "$file is not valid"

old="$(docker ps --filter publish=8000 --format '{{.Names}}')"
[ "$(wc -w <<<"$old")" -le 1 ] || die "more than one container on port 8000: $old"
[ "$old" != "$TEST_NAME" ] || die "$TEST_NAME is still running; remove it first"
if [ -n "$old" ]; then
  busy="$(curl -s -m 5 "$URL/metrics" | awk '/^vllm:num_requests_(running|waiting)[{ ]/ {n += $NF} END {print int(n)}')"
  [ "$busy" = 0 ] || die "$old is answering $busy request(s); try again when it is idle"
fi

# Pull or build while the old server is still up. This creates but does not start the container.
echo "Preparing $model ..."
if ! compose up --no-start > "$out/prepare.log" 2>&1; then
  compose down > /dev/null 2>&1
  tail -5 "$out/prepare.log"; die "could not prepare $model; ${old:-nothing} was not touched"
fi

restore() {
  code=$?
  trap - EXIT; trap '' INT TERM HUP
  docker logs "$TEST_NAME" > "$out/server.log" 2>&1
  compose down --timeout 30 > /dev/null 2>&1 || docker rm -f "$TEST_NAME" > /dev/null 2>&1
  if [ -n "$old" ]; then
    echo "Restarting $old ..."
    back=no
    if docker start "$old" > /dev/null; then
      for ((t = 0; t < START_TIMEOUT; t += POLL)); do
        curl -sf -m 3 "$URL/health" > /dev/null && { back=yes; break; }
        sleep "$POLL"
      done
    fi
    if [ "$back" = yes ]; then echo "$old is back."
    else echo "WARNING: $old did NOT come back. Check: docker logs $old"; code=3; fi
  fi
  case $code in 0) r=PASS ;; 3) r="OLD SERVER NOT RESTORED" ;; *) r=FAIL ;; esac
  echo "$r (exit $code)" > "$out/result.txt"
  echo "Result: $r   Details: $out/"
  exit $code
}
trap restore EXIT
trap 'exit 130' INT TERM HUP

if [ -n "$old" ]; then echo "Stopping $old ..."; docker stop -t 60 "$old" > /dev/null || exit 1; fi

for ((t = 0; t < 60; t += POLL)); do [ "$(free_gb)" -ge "$MIN_FREE_GB" ] && break; sleep "$POLL"; done
if [ "$(free_gb)" -lt "$MIN_FREE_GB" ]; then echo "Only $(free_gb) GB free, need $MIN_FREE_GB."; exit 1; fi

# The Spark shares memory with the system and can freeze when it runs out.
watch_memory() {
  while sleep 2; do
    if [ "$(free_gb)" -lt "$PANIC_FREE_GB" ]; then
      echo "Memory nearly full: stopping $model" | tee "$out/out-of-memory.txt"
      docker kill "$TEST_NAME" > /dev/null 2>&1; return
    fi
  done
}

echo "Starting $model (can take 10 minutes or more) ..."
began=$SECONDS
docker start "$TEST_NAME" > /dev/null || exit 1
watch_memory 9>&- & watcher=$!
ready=no
while [ $((SECONDS - began)) -lt "$START_TIMEOUT" ]; do
  curl -sf -m 3 "$URL/health" > /dev/null && { ready=yes; break; }
  [ "$(docker inspect -f '{{.State.Running}}' "$TEST_NAME" 2>/dev/null)" = true ] || { echo "$model stopped while starting."; break; }
  sleep "$POLL"
done
code=1
if [ "$ready" = yes ]; then
  echo "Ready after $((SECONDS - began))s, $(free_gb) GB free." | tee "$out/startup.txt"
  timeout 900 python3 test_model.py 2>&1 | tee "$out/tests.txt"; code=${PIPESTATUS[0]}
else
  echo "$model was not ready after $((SECONDS - began))s."
fi
kill "$watcher" 2> /dev/null
exit "$code"
