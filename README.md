# Children's Book Maker

An automated children's book production pipeline — takes a story concept and produces a complete
illustrated PDF book. Writes age-appropriate stories, verifies content safety and reading level,
generates illustrations via Replicate AI, designs page layouts, and assembles the final PDF with pandoc.

---

## Workflow Diagram

```
                        config/book-spec.yaml
                               │
                        ┌──────▼──────┐
                        │ write-story │  (Opus — creative writing)
                        └──────┬──────┘
                               │
                  ┌────────────▼─────────────┐
                  │      review-content       │  (Sonnet — content safety)
                  │  approved/needs-revision  │
                  └──┬──────────────────┬─────┘
                     │ needs-revision   │ approved (max 3 rework attempts)
                     └──► write-story  │
                               ┌───────▼────────┐
                               │ check-reading  │  (Haiku — reading level)
                               │    -level      │
                               └──┬──────────┬──┘
                      too-simple/ │          │ on-target
                      too-complex └─►write   │
                                  -story     │
                               ┌─────────────▼─────┐
                               │ create-art-prompts │  (Sonnet — illustration direction)
                               └─────────────┬──────┘
                                             │
                               ┌─────────────▼────────────┐
                               │  generate-illustrations   │  [command: Replicate API]
                               │  scripts/generate-images  │
                               └─────────────┬─────────────┘
                                             │
                               ┌─────────────▼──────┐
                               │   design-layouts    │  (Sonnet — layout design)
                               └─────────────┬───────┘
                                             │
                               ┌─────────────▼──────────┐
                               │     resize-images       │  [command: ImageMagick]
                               └─────────────┬───────────┘
                                             │
                               ┌─────────────▼──────┐
                               │  assemble-pages     │  (Haiku — templating)
                               └─────────────┬───────┘
                                             │
                               ┌─────────────▼──────────┐
                               │       build-pdf         │  [command: pandoc]
                               └─────────────┬───────────┘
                                             │
                               ┌─────────────▼──────┐
                               │   final-review      │  (Sonnet — quality gate)
                               │  approved / needs-  │
                               │     revision        │
                               └───┬─────────────┬───┘
                     needs-revision │             │ approved
                                   │             │
                     design-layouts◄             ▼
                                           output/book.pdf
                                              (SUCCESS)
```

---

## Quick Start

```bash
# 1. Clone and enter the example
cd examples/children-book-maker

# 2. Set your Replicate API token
export REPLICATE_API_TOKEN=your_token_here

# 3. Customize your book (optional — defaults to "Luna and the Starlight Garden")
edit config/book-spec.yaml
edit config/art-style.yaml

# 4. Start the AO daemon
ao daemon start

# 5. Queue a book production run
ao queue enqueue \
  --title "my-childrens-book" \
  --description "Children's book: Luna and the Starlight Garden, ages 4-6" \
  --workflow-ref create-book

# 6. Watch it run
ao daemon stream --pretty

# 7. Your PDF will be at: output/book.pdf
```

### Produce a Series

```bash
# Edit the series spec
edit config/series-spec.yaml

# Queue a series production run
ao queue enqueue \
  --title "luna-wonder-garden-series" \
  --description "4-book series: Luna's Wonder Garden, ages 4-6" \
  --workflow-ref batch-series
```

---

## Agents

| Agent | Model | Role |
|-------|-------|------|
| **story-writer** | `claude-opus-4-6` | Writes the complete story with page breaks, vocabulary targeting, and revision capability |
| **art-director** | `claude-sonnet-4-6` | Creates detailed, character-consistent illustration prompts for Replicate image generation |
| **content-reviewer** | `claude-sonnet-4-6` | Reviews for content safety, age-appropriateness, inclusivity; also does final quality review |
| **reading-level-checker** | `claude-haiku-4-5` | Analyzes Flesch-Kincaid grade level against target age range; flags too-complex/too-simple |
| **layout-designer** | `claude-sonnet-4-6` | Designs page-by-page layout specs: text placement, image sizing, typography, margins |
| **assembler** | `claude-haiku-4-5` | Combines story text, layout specs, and illustration refs into pandoc-ready Markdown |

---

## AO Features Demonstrated

| Feature | Where |
|---------|-------|
| **Multi-model routing** | Opus for creative tasks, Sonnet for review/design, Haiku for analytical/assembly |
| **Decision contracts** | `review-content` (approved/needs-revision/rejected), `check-reading-level` (on-target/too-simple/too-complex), `final-review` (approved/needs-revision/rejected) |
| **Rework loops** | Story revision loops back to `write-story` on content or reading-level failure; layout loops back to `design-layouts` on final review failure |
| **Command phases** | `generate-illustrations` (Replicate API via curl), `resize-images` (ImageMagick), `build-pdf` (pandoc) |
| **MCP servers** | `filesystem` for all file I/O, `sequential-thinking` for structured review and art direction reasoning |
| **Multi-workflow** | `create-book` for single books, `batch-series` for multi-volume series production |
| **Creative pipeline** | Proves AO handles creative media production, not just code generation |

---

## Requirements

### API Keys
| Service | Variable | Get it at |
|---------|----------|-----------|
| Replicate | `REPLICATE_API_TOKEN` | https://replicate.com/account/api-tokens |

### CLI Tools
| Tool | Install | Used for |
|------|---------|----------|
| `pandoc` | `brew install pandoc` | PDF assembly |
| `pdflatex` or `xelatex` | `brew install --cask mactex-no-gui` | pandoc PDF rendering |
| `convert` (ImageMagick) | `brew install imagemagick` | Image resizing |

### Runtime
- Node.js 18+ (for MCP servers via npx)
- AO daemon

---

## Directory Structure

```
examples/children-book-maker/
├── .ao/workflows/
│   ├── agents.yaml          # 6 agents: story-writer, art-director, content-reviewer,
│   │                        #           reading-level-checker, layout-designer, assembler
│   ├── phases.yaml          # 11 phases: write, review, reading-level, art, generate,
│   │                        #             layout, resize, assemble, build, final-review, plan-series
│   ├── workflows.yaml       # 2 workflows: create-book, batch-series
│   ├── mcp-servers.yaml     # filesystem, sequential-thinking, fetch
│   └── schedules.yaml       # (no schedules — on-demand production)
├── config/
│   ├── book-spec.yaml       # Book spec: title, age range, theme, characters, page count
│   ├── art-style.yaml       # Illustration style: medium, palette, character consistency
│   └── series-spec.yaml     # Multi-book series spec (for batch-series workflow)
├── content/                 # Generated by agents (created during workflow)
│   ├── story.md
│   ├── review-notes.json
│   ├── reading-level.json
│   ├── art-prompts.json
│   ├── layouts.json
│   └── final-review.json
├── illustrations/           # Raw illustrations from Replicate (page-NN.png)
├── build/
│   ├── images/              # Resized print-ready illustrations
│   └── book.md              # Pandoc-ready assembled Markdown
├── output/
│   └── book.pdf             # Final assembled PDF
├── scripts/
│   ├── generate-images.sh   # Replicate API image generation
│   ├── resize-images.sh     # ImageMagick resize for print
│   └── build-pdf.sh         # Pandoc PDF assembly
└── README.md
```
