#!/usr/bin/env bash
# generate-images.sh
# Generates illustrations for each page using the Replicate API.
# Reads content/art-prompts.json and writes illustrations/page-NN.png

set -euo pipefail

# ── Validation ─────────────────────────────────────────────────────────────────
if [[ -z "${REPLICATE_API_TOKEN:-}" ]]; then
  echo "ERROR: REPLICATE_API_TOKEN environment variable is not set."
  echo "Get your token from https://replicate.com/account/api-tokens"
  exit 1
fi

if [[ ! -f "content/art-prompts.json" ]]; then
  echo "ERROR: content/art-prompts.json not found. Run create-art-prompts phase first."
  exit 1
fi

mkdir -p illustrations

# ── Model selection ─────────────────────────────────────────────────────────────
# Using Stable Diffusion XL for high-quality, consistent illustration style
MODEL="stability-ai/stable-diffusion-xl-base-1.0"
MODEL_VERSION="39ed52f2a78e934b3ba6e2a89f5b1c712de7dfea535525255b1aa35c5565e08b"

# ── Helper: poll prediction until done ──────────────────────────────────────────
wait_for_prediction() {
  local prediction_id="$1"
  local max_attempts=60   # 5 minutes max (5s intervals)
  local attempt=0

  while [[ $attempt -lt $max_attempts ]]; do
    local response
    response=$(curl -s \
      -H "Authorization: Token ${REPLICATE_API_TOKEN}" \
      "https://api.replicate.com/v1/predictions/${prediction_id}")

    local status
    status=$(echo "$response" | python3 -c "import sys,json; print(json.load(sys.stdin)['status'])")

    case "$status" in
      succeeded)
        echo "$response" | python3 -c "import sys,json; print(json.load(sys.stdin)['output'][0])"
        return 0
        ;;
      failed|canceled)
        echo "ERROR: Prediction $prediction_id failed: $status" >&2
        echo "$response" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('error','unknown error'))" >&2
        return 1
        ;;
      *)
        echo "  Waiting... ($status)" >&2
        sleep 5
        ((attempt++))
        ;;
    esac
  done

  echo "ERROR: Prediction timed out after $(( max_attempts * 5 )) seconds." >&2
  return 1
}

# ── Generate illustrations ───────────────────────────────────────────────────────
echo "Reading art prompts from content/art-prompts.json..."
PAGE_COUNT=$(python3 -c "import json; data=json.load(open('content/art-prompts.json')); print(len(data))")
echo "Found $PAGE_COUNT page prompts to generate."

for i in $(seq 0 $(( PAGE_COUNT - 1 ))); do
  PAGE_NUM=$(python3 -c "import json; data=json.load(open('content/art-prompts.json')); print(data[$i]['page'])")
  PROMPT=$(python3 -c "import json; data=json.load(open('content/art-prompts.json')); print(data[$i]['prompt'])")
  NEG_PROMPT=$(python3 -c "import json; data=json.load(open('content/art-prompts.json')); print(data[$i].get('negative_prompt', 'ugly, blurry, bad anatomy, extra limbs, watermark, signature, text'))")

  # Zero-pad page number for consistent filenames
  FILENAME=$(printf "illustrations/page-%02d.png" "$PAGE_NUM")

  if [[ -f "$FILENAME" ]]; then
    echo "Page $PAGE_NUM: Already exists, skipping ($FILENAME)"
    continue
  fi

  echo "Page $PAGE_NUM: Generating illustration..."
  echo "  Prompt: ${PROMPT:0:80}..."

  # Submit prediction to Replicate
  PREDICTION_RESPONSE=$(curl -s -X POST \
    -H "Authorization: Token ${REPLICATE_API_TOKEN}" \
    -H "Content-Type: application/json" \
    --data "{
      \"version\": \"${MODEL_VERSION}\",
      \"input\": {
        \"prompt\": \"${PROMPT}\",
        \"negative_prompt\": \"${NEG_PROMPT}\",
        \"width\": 1024,
        \"height\": 1024,
        \"num_inference_steps\": 30,
        \"guidance_scale\": 7.5,
        \"scheduler\": \"K_EULER\"
      }
    }" \
    "https://api.replicate.com/v1/predictions")

  PREDICTION_ID=$(echo "$PREDICTION_RESPONSE" | python3 -c "import sys,json; print(json.load(sys.stdin)['id'])")

  if [[ -z "$PREDICTION_ID" ]]; then
    echo "ERROR: Failed to create prediction for page $PAGE_NUM"
    echo "$PREDICTION_RESPONSE"
    exit 1
  fi

  echo "  Prediction ID: $PREDICTION_ID — waiting for completion..."
  IMAGE_URL=$(wait_for_prediction "$PREDICTION_ID")

  # Download the generated image
  echo "  Downloading from: $IMAGE_URL"
  curl -s -L "$IMAGE_URL" -o "$FILENAME"

  if [[ -f "$FILENAME" ]]; then
    FILE_SIZE=$(wc -c < "$FILENAME")
    echo "  Saved: $FILENAME (${FILE_SIZE} bytes)"
  else
    echo "ERROR: Failed to download image for page $PAGE_NUM"
    exit 1
  fi

  # Brief pause between generations to avoid rate limiting
  sleep 2
done

echo ""
echo "Image generation complete!"
echo "Generated $(ls illustrations/page-*.png 2>/dev/null | wc -l) illustrations in illustrations/"
