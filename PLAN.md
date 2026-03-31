# Children's Book Maker — Workflow Plan

## Overview

An automated children's book production pipeline that takes a story concept and produces a complete illustrated book. The pipeline writes age-appropriate stories, generates illustration prompts, creates images via Replicate API, verifies reading level, assembles page layouts, and produces a final PDF.

This example showcases AO as a creative production tool — not a coding assistant — with multi-model routing, content safety gates, reading-level verification, rework loops, and command phases for real tools (pandoc, imagemagick).

## Agents

| Agent | Model | Role |
|-------|-------|------|
| **story-writer** | claude-opus-4-6 | Writes the story text — creative prose, age-appropriate vocabulary, narrative arc |
| **art-director** | claude-sonnet-4-6 | Creates detailed illustration prompts for each page spread, maintains visual consistency |
| **content-reviewer** | claude-sonnet-4-6 | Reviews story for content safety, age-appropriateness, and educational value |
| **reading-level-checker** | claude-haiku-4-5 | Analyzes text for reading level (Flesch-Kincaid, word complexity, sentence length) |
| **layout-designer** | claude-sonnet-4-6 | Designs page layout specs — text placement, image sizing, typography directions |
| **assembler** | claude-haiku-4-5 | Generates the final Markdown/HTML for pandoc assembly, writes metadata |

## MCP Servers

| Server | Purpose |
|--------|---------|
| **filesystem** | Read/write all project files — story text, prompts, layouts, configs |
| **sequential-thinking** | Structured reasoning for content review and reading-level analysis |
| **fetch** | Call Replicate API to generate illustrations via HTTP |

## Workflows

### 1. `create-book` (default, on-demand)

The main production pipeline — takes a story concept and produces a complete illustrated PDF book.

**Phase pipeline:**

```
write-story
    ↓
review-content ──→ [approved] ──→ check-reading-level
    │                                    ↓
    │                              [on-target] ──→ create-art-prompts
    │                                    │              ↓
    ↓ [needs-revision]              [too-complex     generate-illustrations (command: Replicate API)
    │  → rework to write-story]      or too-simple        ↓
    │                                → rework to      design-layouts
    ↓ [rejected]                      write-story]        ↓
    → FAIL                                            assemble-pages
                                                          ↓
                                                      build-pdf (command: pandoc)
                                                          ↓
                                                      resize-images (command: imagemagick)
                                                          ↓
                                                      final-review
                                                          ↓ [approved] → SUCCESS
                                                          ↓ [needs-revision] → rework to design-layouts
                                                          ↓ [rejected] → FAIL
```

### 2. `batch-series` (on-demand)

Produces a series of books sharing a theme/character. Runs `create-book` logic per volume with a series-planning phase upfront.

**Phase pipeline:**

```
plan-series
    ↓
write-story
    ↓
(... same as create-book from review-content onward ...)
```

## Phases (detailed)

### write-story
- **Agent:** story-writer (Opus — best creative writing)
- **Input:** `config/book-spec.yaml` (title, age range, theme, page count, characters)
- **Output:** `content/story.md` (full story text with page break markers)
- **Behavior:** Reads the book spec. Writes a complete story with `<!-- PAGE BREAK -->` markers separating spreads. Targets vocabulary and sentence complexity for the specified age range. Includes character descriptions for the art director.

### review-content
- **Agent:** content-reviewer (Sonnet — balanced judgment)
- **Input:** `content/story.md`, `config/book-spec.yaml`
- **Output:** `content/review-notes.json`
- **Decision contract:** `{ verdict: "approved" | "needs-revision" | "rejected", safety_flags: [], age_appropriateness: "pass" | "fail", educational_value: 1-5, revision_notes: string }`
- **Checks:** Violence/scary content for age range, stereotypes, inclusivity, positive messaging, vocabulary appropriateness
- **Rework:** On `needs-revision`, returns to `write-story` with specific revision notes

### check-reading-level
- **Agent:** reading-level-checker (Haiku — fast, analytical)
- **Input:** `content/story.md`, `config/book-spec.yaml`
- **Output:** `content/reading-level.json`
- **Decision contract:** `{ verdict: "on-target" | "too-simple" | "too-complex", target_age: string, measured_grade_level: number, avg_sentence_length: number, avg_word_syllables: number, complex_words: [], suggestions: [] }`
- **Rework:** On `too-simple` or `too-complex`, returns to `write-story` with level adjustment notes

### create-art-prompts
- **Agent:** art-director (Sonnet — visual reasoning)
- **Input:** `content/story.md`, `config/book-spec.yaml`, `config/art-style.yaml`
- **Output:** `content/art-prompts.json` (array of per-page illustration prompts)
- **Behavior:** Creates detailed, consistent illustration prompts for each page spread. Maintains character appearance consistency across pages. References the art style guide for medium, palette, and mood.

### generate-illustrations
- **Mode:** command
- **Command:** `bash scripts/generate-images.sh`
- **Behavior:** Reads `content/art-prompts.json`, calls Replicate API (SDXL or Flux) for each prompt, saves images to `illustrations/page-NN.png`. Uses `REPLICATE_API_TOKEN` env var.
- **Timeout:** 600 seconds (image generation is slow)

### design-layouts
- **Agent:** layout-designer (Sonnet — design reasoning)
- **Input:** `content/story.md`, `content/art-prompts.json`, `illustrations/` directory, `config/book-spec.yaml`
- **Output:** `content/layouts.json` (per-page layout specs: text position, font size, image placement, margins)
- **Behavior:** Designs the visual layout for each page spread. Specifies text placement (top/bottom/overlay), font sizing appropriate for age range, image cropping/positioning, and margin specs.

### assemble-pages
- **Agent:** assembler (Haiku — fast, templating)
- **Input:** `content/story.md`, `content/layouts.json`, `illustrations/`, `config/book-spec.yaml`
- **Output:** `build/book.md` (pandoc-ready Markdown with embedded images and layout directives)
- **Behavior:** Combines story text, layout specs, and illustration references into a single Markdown document ready for pandoc conversion. Adds YAML frontmatter for pandoc metadata (title, author, page size).

### resize-images
- **Mode:** command
- **Command:** `bash scripts/resize-images.sh`
- **Behavior:** Uses imagemagick to resize/optimize all illustrations to print-ready dimensions (based on page size from book spec). Outputs to `build/images/`.

### build-pdf
- **Mode:** command
- **Command:** `bash scripts/build-pdf.sh`
- **Behavior:** Runs `pandoc build/book.md -o output/book.pdf` with appropriate flags for page size, margins, and image embedding. Produces the final PDF in `output/`.

### final-review
- **Agent:** content-reviewer (Sonnet)
- **Input:** `output/book.pdf` (via filesystem), `config/book-spec.yaml`
- **Output:** `content/final-review.json`
- **Decision contract:** `{ verdict: "approved" | "needs-revision" | "rejected", layout_quality: 1-5, text_image_alignment: 1-5, overall_quality: 1-5, notes: string }`
- **Rework:** On `needs-revision`, returns to `design-layouts` for layout adjustments

### plan-series
- **Agent:** story-writer (Opus)
- **Input:** `config/series-spec.yaml`
- **Output:** `content/series-plan.json` (per-volume specs: title, theme variation, character arc progression)
- **Behavior:** Plans a multi-book series with consistent characters, progressive themes, and an overarching narrative arc. Writes individual `config/book-spec.yaml` per volume.

## Supporting Files

### Config Files
- `config/book-spec.yaml` — Book specification: title, age range (e.g., "4-6"), theme, page count, characters, setting
- `config/art-style.yaml` — Art style guide: medium (watercolor/digital/pencil), color palette, mood, character design notes
- `config/series-spec.yaml` — (Optional) Series specification for batch-series workflow

### Scripts
- `scripts/generate-images.sh` — Calls Replicate API for each art prompt, saves PNGs
- `scripts/resize-images.sh` — Imagemagick resize/optimize for print dimensions
- `scripts/build-pdf.sh` — Pandoc PDF assembly with layout settings

### Sample Data
- `config/book-spec.yaml` — Pre-filled example: "Luna and the Starlight Garden", ages 4-6, 12 pages
- `config/art-style.yaml` — Pre-filled: watercolor style, warm earth tones, whimsical

## Directory Structure

```
examples/children-book-maker/
├── .ao/workflows/
│   ├── agents.yaml
│   ├── phases.yaml
│   ├── workflows.yaml
│   ├── mcp-servers.yaml
│   └── schedules.yaml
├── config/
│   ├── book-spec.yaml          # Book specification (title, age range, pages, characters)
│   ├── art-style.yaml          # Illustration style guide
│   └── series-spec.yaml        # Optional series planning spec
├── content/
│   ├── story.md                # Generated story text
│   ├── review-notes.json       # Content review results
│   ├── reading-level.json      # Reading level analysis
│   ├── art-prompts.json        # Per-page illustration prompts
│   ├── layouts.json            # Page layout specifications
│   └── final-review.json       # Final quality review
├── illustrations/              # Generated illustration PNGs
├── build/
│   ├── book.md                 # Pandoc-ready assembled book
│   └── images/                 # Resized print-ready images
├── output/
│   └── book.pdf                # Final assembled PDF
├── scripts/
│   ├── generate-images.sh      # Replicate API image generation
│   ├── resize-images.sh        # Imagemagick processing
│   └── build-pdf.sh            # Pandoc PDF assembly
├── CLAUDE.md                   # Agent context and conventions
└── README.md                   # User-facing documentation
```

## AO Features Demonstrated

- **Multi-model routing**: Opus for creative writing, Sonnet for visual/review tasks, Haiku for analytical/assembly tasks
- **Decision contracts**: Content safety gate (approved/needs-revision/rejected), reading level check (on-target/too-simple/too-complex), final quality review
- **Rework loops**: Story revision on content safety or reading level failure, layout revision on final review failure
- **Command phases**: Real CLI tools — Replicate API via curl, imagemagick for image processing, pandoc for PDF assembly
- **MCP servers**: filesystem (read/write all files), sequential-thinking (structured review reasoning), fetch (Replicate API calls)
- **Multi-workflow**: Single book production + batch series production
- **Creative pipeline**: Proves AO handles non-coding creative production workflows
