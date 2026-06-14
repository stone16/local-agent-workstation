# AI Presentation — reference deck

A reference copy of the web slide deck **"从 Chat 到 Agent 101 · Script V1"**
(*From Chat to Agent 101*), kept here as background material for the
`local-agent-workstation` skill. It is a static snapshot — **not** part of the
skill's runtime or test surface.

## Contents

| File | What it is |
|---|---|
| `index.html` | The self-contained web slide deck (inline CSS + JS). |
| `images/` | The five figures the deck references via relative `images/…` paths. |

`index.html` and `images/` must stay siblings so the deck's relative image
paths keep resolving.

## Viewing

Open `index.html` in any modern browser. The slide content and the local images
render offline; for full fidelity the deck also pulls **Google Fonts**, the
**motion** animation library, and **lucide** icons from public CDNs at runtime,
so a network connection is needed for those.

## Provenance

Exported from the `ai-presentation` project in the author's Obsidian vault. Only
the deck and the images it actually references are included here; unrelated
project files were intentionally left out.
