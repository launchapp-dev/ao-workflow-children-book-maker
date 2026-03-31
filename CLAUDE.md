# Children's Book Maker — Agent Context

## What This Project Does

This is an automated children's book production pipeline. It takes a story concept defined in
`config/book-spec.yaml` and produces a complete illustrated PDF book. Each workflow run:
1. Writes a story (claude-opus-4-6)
2. Reviews for content safety (claude-sonnet-4-6)
3. Checks reading level (claude-haiku-4-5)
4. Creates illustration prompts (claude-sonnet-4-6)
5. Generates illustrations via Replicate API (bash script)
6. Designs page layouts (claude-sonnet-4-6)
7. Resizes images for print (ImageMagick bash script)
8. Assembles final Markdown (claude-haiku-4-5)
9. Builds the PDF (pandoc bash script)
10. Final quality review (claude-sonnet-4-6)

## File Conventions

### Input (read-only for agents)
- `config/book-spec.yaml` — **The source of truth for the book.** Contains title, age range,
  page count, characters, theme. Read this at the start of every phase.
- `config/art-style.yaml` — Illustration style guide. Used by art-director and layout-designer.
- `config/series-spec.yaml` — Series specification. Only used by plan-series phase in batch-series workflow.

### Generated (written by agents)
- `content/story.md` — The story text. Written by story-writer. Uses `<!-- PAGE BREAK -->` markers
  to separate page spreads. Includes `<!-- ILLUSTRATION NOTE: ... -->` comments.
- `content/review-notes.json` — Content review results. Written by content-reviewer (review-content phase).
- `content/reading-level.json` — Reading level analysis. Written by reading-level-checker.
- `content/art-prompts.json` — Illustration prompts array. Written by art-director. One object per page spread.
- `content/layouts.json` — Page layout specs. Written by layout-designer. One object per page spread.
- `content/final-review.json` — Final quality review. Written by content-reviewer (final-review phase).
- `build/book.md` — Assembled pandoc-ready Markdown. Written by assembler.

### Generated (written by command phases)
- `illustrations/page-NN.png` — Raw generated images (1024x1024) from Replicate.
- `build/images/page-NN.png` — Resized print-ready images (1275x1275 at 150 DPI).
- `output/book.pdf` — Final assembled PDF book.

## Decision Contracts

### review-content phase
```json
{
  "verdict": "approved" | "needs-revision" | "rejected",
  "safety_flags": ["..."],
  "age_appropriateness": "pass" | "fail",
  "educational_value": 1-5,
  "inclusivity_score": 1-5,
  "revision_notes": "...",
  "reasoning": "..."
}
```
- `approved` → advances to check-reading-level
- `needs-revision` → loops back to write-story (max 3 attempts)
- `rejected` → workflow fails

### check-reading-level phase
```json
{
  "verdict": "on-target" | "too-simple" | "too-complex",
  "target_age": "4-6",
  "measured_grade_level": 1.5,
  "word_count": 320,
  "avg_sentence_length": 6.2,
  "avg_word_syllables": 1.3,
  "complex_words": ["..."],
  "suggestions": ["..."],
  "reasoning": "..."
}
```
- `on-target` → advances to create-art-prompts
- `too-simple` or `too-complex` → loops back to write-story (max 2 attempts)

### final-review phase
```json
{
  "verdict": "approved" | "needs-revision" | "rejected",
  "layout_quality": 1-5,
  "text_image_alignment": 1-5,
  "overall_quality": 1-5,
  "notes": "..."
}
```
- `approved` → workflow succeeds, PDF in output/book.pdf
- `needs-revision` → loops back to design-layouts (max 2 attempts)
- `rejected` → workflow fails

## Age Range Guidelines

| Age Range | FK Grade | Avg Sentence (words) | Avg Syllables | Notes |
|-----------|----------|---------------------|---------------|-------|
| 3-5 | 0-1 | 4-8 | <1.5 | Simple words, optional rhyme, repetition OK |
| 6-8 | 1-3 | 6-12 | <1.8 | Mix simple/moderate, compound sentences OK |
| 9-12 | 3-6 | 8-16 | <2.0 | Varied vocabulary, nuanced themes |

## Story Format (content/story.md)

```markdown
# [Title]

## Character Guide
**[Character Name]**: [Physical appearance description for illustrator consistency]

---

[Story text for page 1 spread]

<!-- ILLUSTRATION NOTE: Scene description for art director -->

<!-- PAGE BREAK -->

[Story text for page 2 spread]
...
```

## Art Prompts Format (content/art-prompts.json)

```json
[
  {
    "page": 1,
    "scene_description": "...",
    "prompt": "watercolor illustration, [detailed 50-120 word prompt]",
    "negative_prompt": "realistic photo, extra fingers, blurry, text, watermark",
    "character_refs": ["Luna: dark curly hair, yellow star nightgown, glass lantern"],
    "composition": "full-bleed | vignette | spot-illustration | split-horizontal"
  }
]
```

## Layout Specs Format (content/layouts.json)

```json
[
  {
    "page": 0,
    "type": "title-page",
    "text_position": "bottom",
    "font_size_pt": 36,
    "image_position": "full",
    "image_size_percent": 100,
    "margins": {"top": 20, "bottom": 20, "left": 25, "right": 25},
    "background_color": "#FFF8E7",
    "notes": "..."
  }
]
```

## Scripts

These are called by command phases — do not call them directly:
- `scripts/generate-images.sh` — Requires `REPLICATE_API_TOKEN` env var
- `scripts/resize-images.sh` — Requires ImageMagick (`convert`)
- `scripts/build-pdf.sh` — Requires pandoc + pdflatex or xelatex

## Running Locally (for development)

```bash
# Start daemon
ao daemon start

# Queue a book
ao queue enqueue \
  --title "test-book" \
  --description "Test run: Luna and the Starlight Garden" \
  --workflow-ref create-book

# Monitor
ao daemon stream --pretty
ao task list
```
