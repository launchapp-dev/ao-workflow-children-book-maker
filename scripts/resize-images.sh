#!/usr/bin/env bash
# resize-images.sh
# Resizes and optimizes illustrations for print-ready PDF embedding.
# Uses ImageMagick to convert to the target page dimensions.
# Input:  illustrations/page-NN.png (raw, 1024x1024 from Replicate)
# Output: build/images/page-NN.png  (print-ready at target DPI and size)

set -euo pipefail

# ── Validation ─────────────────────────────────────────────────────────────────
if ! command -v convert &>/dev/null; then
  echo "ERROR: ImageMagick 'convert' command not found."
  echo "Install with: brew install imagemagick  (macOS)"
  echo "              apt install imagemagick    (Ubuntu/Debian)"
  exit 1
fi

if [[ ! -d "illustrations" ]] || [[ -z "$(ls illustrations/page-*.png 2>/dev/null)" ]]; then
  echo "ERROR: No illustrations found in illustrations/. Run generate-illustrations phase first."
  exit 1
fi

mkdir -p build/images

# ── Target specs (from book-spec.yaml — 8.5x8.5 inch page at 150 DPI for PDF) ──
# For print: 300 DPI; for screen PDF: 150 DPI is sufficient and keeps file size manageable
TARGET_DPI=150
PAGE_SIZE_INCHES=8.5
TARGET_PX=$(python3 -c "print(int(${TARGET_DPI} * ${PAGE_SIZE_INCHES}))")  # 1275 px at 150 DPI

echo "Resizing illustrations for print PDF..."
echo "Target: ${TARGET_PX}x${TARGET_PX}px at ${TARGET_DPI} DPI"
echo ""

PROCESSED=0
FAILED=0

for INPUT in illustrations/page-*.png; do
  BASENAME=$(basename "$INPUT")
  OUTPUT="build/images/${BASENAME}"

  if [[ -f "$OUTPUT" ]]; then
    echo "  $BASENAME: Already processed, skipping"
    continue
  fi

  echo -n "  Processing $BASENAME... "

  # ImageMagick pipeline:
  # 1. Resize to target dimensions with Lanczos resampling (best for illustrations)
  # 2. Set DPI metadata for PDF embedding
  # 3. Apply slight unsharp mask to preserve illustration detail after resize
  # 4. Optimize PNG compression
  if convert "$INPUT" \
    -resize "${TARGET_PX}x${TARGET_PX}^" \
    -gravity center \
    -extent "${TARGET_PX}x${TARGET_PX}" \
    -units PixelsPerInch \
    -density "${TARGET_DPI}" \
    -unsharp 0x0.5+0.5+0.05 \
    -strip \
    -define png:compression-level=9 \
    "$OUTPUT" 2>/dev/null; then
    FILE_SIZE=$(wc -c < "$OUTPUT")
    FILE_KB=$(( FILE_SIZE / 1024 ))
    echo "OK (${FILE_KB} KB)"
    ((PROCESSED++))
  else
    echo "FAILED"
    ((FAILED++))
  fi
done

echo ""
echo "Resize complete: ${PROCESSED} processed, ${FAILED} failed"
echo "Output: build/images/ ($(ls build/images/page-*.png 2>/dev/null | wc -l) files)"

if [[ $FAILED -gt 0 ]]; then
  echo "WARNING: Some images failed to process. Check ImageMagick output above."
  exit 1
fi
