# Option Catalog

This catalog is the user-facing view of the same atoms. Required atoms are still
shown because users may keep, upgrade, decline, or decide later; optional atoms
are explicitly surfaced so no atom remains unseen.

| Atom | Required | Default recommendation | User-facing behavior | Source | Shape |
|---|---:|---|---|---|---|
| `git` | yes | keep or install | Show detected version and offer keep/upgrade/skip | https://git-scm.com/downloads/mac / https://git-scm.com/downloads/win | command |
| `github_cli` | yes | keep or install | Show detected version and offer keep/upgrade/skip | https://cli.github.com/manual/installation | command |
| `node_lts` | yes | keep if LTS-compatible | Show Node, npm, and npx versions | https://nodejs.org/en/download | command |
| `python3` | yes | keep or install | Show `python3`/`py` version and PATH hint | https://www.python.org/downloads/ | command |
| `uv` | yes | install if missing | Show installer command before running | https://docs.astral.sh/uv/getting-started/installation/ | command |
| `ripgrep` | yes | install if missing | Explain it powers fast repo search | https://github.com/BurntSushi/ripgrep#installation | command |
| `fd` | yes | install if missing | Explain it powers fast file discovery | https://github.com/sharkdp/fd#installation | command |
| `jq` | yes | install if missing | Explain JSON scripting usage | https://jqlang.github.io/jq/download/ | command |
| `pandoc` | yes | install if missing | Explain document conversion usage | https://pandoc.org/installing.html | command |
| `codex_cli` | yes | install if missing | Show official installer and auth next step | https://github.com/openai/codex / https://developers.openai.com/codex/cli | command |
| `cc_switch` | yes | decide explicitly | manual-step - open release page; do not guess package name | https://github.com/farion1231/cc-switch | manual-step - release artifact selection changes by platform |
| `superpowers` | yes | install or explain | manual-step - use agent plugin marketplace flow | https://github.com/obra/superpowers | manual-step - installed through agent plugin UI/commands |
| `base_skills` | yes | copy bundled baseline | manual-step - user chooses copy/symlink/junction target | https://code.claude.com/docs/en/skills | manual-step - local bundle source is chosen by this skill |
| `vscode` | no | yes | Ask before installing or configuring | https://code.visualstudio.com/download | command |
| `cursor` | no | yes | manual-step - ask before opening official download | https://cursor.com/download | manual-step - desktop download flow is user-facing |
| `python_language_support` | no | conditional | Ask only when an editor/Python workflow is selected | https://code.visualstudio.com/docs/languages/python | command |
| `tableau` | no | yes | manual-step - open official page; do not bypass forms | https://www.tableau.com/products/desktop-free/download / https://www.tableau.com/support/releases | manual-step - forms and licensing must not be bypassed |
| `academic_research_skills` | no | yes | manual-step - ask before plugin marketplace install | https://github.com/imbad0202/academic-research-skills | manual-step - installed through Claude plugin commands |
| `chrome_devtools_mcp` | no | no | manual-step - explain capabilities and risk, then record decision | https://github.com/ChromeDevTools/chrome-devtools-mcp / https://developer.chrome.com/docs/devtools/agents/get-started | manual-step - v1 records explained/decide-later only |
| `crawl4ai_mcp` | no | no | manual-step - explain crawler/MCP tradeoffs, then record decision | https://github.com/unclecode/crawl4ai / https://docs.crawl4ai.com/ | manual-step - no default MCP config in v1 |
| `hooks` | no | no | manual-step - explain possible hooks; do not install | https://code.claude.com/docs/en/settings | manual-step - hooks are explained, not installed |

## Command Snippets

```sh
# Required commandable atoms
brew install git gh node python uv ripgrep fd jq pandoc
curl -fsSL https://chatgpt.com/codex/install.sh | sh

# Windows equivalents
winget install --id Git.Git -e
winget install --id GitHub.cli -e
winget install --id OpenJS.NodeJS.LTS -e
winget install --id Python.Python.3 -e
powershell -ExecutionPolicy ByPass -c "irm https://astral.sh/uv/install.ps1 | iex"
winget install --id BurntSushi.ripgrep.MSVC -e
winget install --id sharkdp.fd -e
winget install --id jqlang.jq -e
winget install --id JohnMacFarlane.Pandoc -e
powershell -ExecutionPolicy ByPass -c "irm https://chatgpt.com/codex/install.ps1 | iex"

# Optional commandable atoms
brew install --cask visual-studio-code
winget install --id Microsoft.VisualStudioCode -e
code --install-extension ms-python.python
```
