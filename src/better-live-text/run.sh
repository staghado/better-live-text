#!/bin/bash
set -euo pipefail
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/usr/sbin:/bin"

SERVER_URL="http://localhost:8080"
MAX_DIM=768
CONTEXT_SIZE=4096

MODEL="staghado/LightOnOCR-2-1B"
QUANT="Q4_K_M"
HF_REPO="${MODEL}-${QUANT}-GGUF"

server_ready() {
    curl -sf --max-time 1 "$SERVER_URL/health" >/dev/null 2>&1
}

ensure_server() {
    server_ready && return
    llama-server -hf "$HF_REPO" -c "$CONTEXT_SIZE" \
        --temp 0.2 --top-k 0 --top-p 0.9 \
        >"${TMPDIR:-/tmp}/llama-server.log" 2>&1 &
    for _ in $(seq 120); do
        server_ready && return
        sleep 0.5
    done
    exit 1
}

screenshot_path="${1:-}"
if [ -z "$screenshot_path" ]; then
    screenshot_path=$(mktemp "${TMPDIR:-/tmp}/blt_XXXXXX.png")
    screencapture -i "$screenshot_path"
fi

[ ! -s "$screenshot_path" ] && exit 0

ensure_server

sips -Z "$MAX_DIM" "$screenshot_path" >/dev/null 2>&1

img_b64=$(base64 -i "$screenshot_path")
rm -f "$screenshot_path"

result=$(curl -sf --max-time 120 "$SERVER_URL/v1/chat/completions" \
    -H "Content-Type: application/json" \
    -d "$(jq -n --arg img "$img_b64" '{
        messages: [{role: "user", content: [
            {type: "image_url", image_url: {url: ("data:image/png;base64," + $img)}}
        ]}]
    }')")

echo "$result" | jq -r '.choices[0].message.content' | pbcopy
