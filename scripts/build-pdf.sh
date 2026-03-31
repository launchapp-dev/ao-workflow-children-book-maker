#!/usr/bin/env bash
# build-pdf.sh
# Assembles the final PDF from build/book.md using pandoc + LaTeX (pdflatex).
# Output: output/book.pdf

set -euo pipefail

# ── Validation ─────────────────────────────────────────────────────────────────
if ! command -v pandoc &>/dev/null; then
  echo "ERROR: pandoc not found."
  echo "Install with: brew install pandoc  (macOS)"
  echo "              apt install pandoc   (Ubuntu/Debian)"
  exit 1
fi

if ! command -v pdflatex &>/dev/null && ! command -v xelatex &>/dev/null; then
  echo "ERROR: No LaTeX engine found (pdflatex or xelatex required)."
  echo "Install with: brew install --cask mactex-no-gui  (macOS)"
  echo "              apt install texlive-xetex           (Ubuntu/Debian)"
  exit 1
fi

if [[ ! -f "build/book.md" ]]; then
  echo "ERROR: build/book.md not found. Run assemble-pages phase first."
  exit 1
fi

mkdir -p output

# ── Select LaTeX engine ────────────────────────────────────────────────────────
if command -v xelatex &>/dev/null; then
  PDF_ENGINE="xelatex"
  echo "Using XeLaTeX engine (supports custom fonts)"
else
  PDF_ENGINE="pdflatex"
  echo "Using pdfLaTeX engine"
fi

# ── Build the PDF ──────────────────────────────────────────────────────────────
echo "Building PDF from build/book.md..."
echo "Output: output/book.pdf"
echo ""

# Extract title from frontmatter for the output filename
TITLE=$(python3 -c "
import re, sys
with open('build/book.md') as f:
    content = f.read()
match = re.search(r'^title:\s*[\"\'](.*?)[\"\']', content, re.MULTILINE)
if match:
    # Sanitize for filename
    title = match.group(1).lower()
    title = re.sub(r'[^a-z0-9]+', '-', title).strip('-')
    print(title[:50])
else:
    print('book')
" 2>/dev/null || echo "book")

OUTPUT_FILE="output/${TITLE}.pdf"

# pandoc command:
# --pdf-engine: use XeLaTeX or pdfLaTeX
# --variable geometry: square page with tight margins for children's book
# --variable mainfont: if using XeLaTeX, set a readable font
# --resource-path: tells pandoc where to find images (build/ directory)
# -V classoption=oneside: single-sided layout
# --dpi: image resolution for embedding
PANDOC_ARGS=(
  "build/book.md"
  "--pdf-engine=${PDF_ENGINE}"
  "--resource-path=build:build/images:."
  "--variable=geometry:paperwidth=8.5in,paperheight=8.5in,margin=0.5in"
  "--variable=classoption:oneside"
  "--dpi=150"
  "--output=${OUTPUT_FILE}"
)

if [[ "$PDF_ENGINE" == "xelatex" ]]; then
  PANDOC_ARGS+=("--variable=mainfont:Palatino")
fi

echo "Running: pandoc ${PANDOC_ARGS[*]}"
echo ""

if pandoc "${PANDOC_ARGS[@]}"; then
  FILE_SIZE=$(wc -c < "$OUTPUT_FILE")
  FILE_KB=$(( FILE_SIZE / 1024 ))
  echo ""
  echo "SUCCESS: PDF built at ${OUTPUT_FILE} (${FILE_KB} KB)"

  # Also copy to predictable path
  cp "$OUTPUT_FILE" "output/book.pdf"
  echo "Copied to: output/book.pdf"
else
  echo ""
  echo "ERROR: pandoc failed to build the PDF."
  echo "Check build/book.md for syntax errors."
  exit 1
fi
