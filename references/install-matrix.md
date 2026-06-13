# Install Matrix

Each row names the canonical atom, platform strategy, verification command, and
official source. `manual-step` means the installer must show the official page
and record the user's final decision instead of guessing a privileged or
login-walled install.

| Atom | Required | Category | macOS strategy | Windows strategy | Verify | Source | Shape |
|---|---:|---|---|---|---|---|---|
| `git` | yes | foundation | Homebrew or git-scm installer | winget or Git for Windows | `git --version` | https://git-scm.com/downloads/mac / https://git-scm.com/downloads/win | command |
| `github_cli` | yes | foundation | Homebrew `gh` | winget `GitHub.cli` | `gh --version` | https://cli.github.com/manual/installation | command |
| `node_lts` | yes | runtime | Homebrew or nvm fallback | winget or nvm-windows fallback | `node --version`, `npm --version`, `npx --version` | https://nodejs.org/en/download | command |
| `python3` | yes | runtime | Homebrew or python.org installer | winget or python.org installer | `python3 --version` or `py --version` | https://www.python.org/downloads/ | command |
| `uv` | yes | runtime | Astral installer or Homebrew | Astral PowerShell installer | `uv --version` | https://docs.astral.sh/uv/getting-started/installation/ | command |
| `ripgrep` | yes | cli-tools | Homebrew `ripgrep` | winget or cargo fallback | `rg --version` | https://github.com/BurntSushi/ripgrep#installation | command |
| `fd` | yes | cli-tools | Homebrew `fd` | winget or cargo fallback | `fd --version` | https://github.com/sharkdp/fd#installation | command |
| `jq` | yes | cli-tools | Homebrew `jq` | winget `jqlang.jq` | `jq --version` | https://jqlang.github.io/jq/download/ | command |
| `pandoc` | yes | document-tools | Homebrew `pandoc` | winget `JohnMacFarlane.Pandoc` | `pandoc --version` | https://pandoc.org/installing.html | command |
| `codex_cli` | yes | agent-cli | OpenAI installer, Homebrew, or npm fallback | OpenAI PowerShell installer or npm fallback | `codex --version` | https://github.com/openai/codex / https://developers.openai.com/codex/cli | command |
| `cc_switch` | yes | agent-cli | GitHub release | GitHub release | `cc-switch --version` | https://github.com/farion1231/cc-switch | manual-step - release artifact selection changes by platform |
| `superpowers` | yes | skills | Official plugin marketplace | Official plugin marketplace | skills directory exists | https://github.com/obra/superpowers | manual-step - installed through agent plugin UI/commands |
| `base_skills` | yes | skills | Copy or symlink bundled skills | Copy or junction bundled skills | skills directory listing | https://code.claude.com/docs/en/skills | manual-step - local bundle source is chosen by this skill |
| `vscode` | no | editor | Homebrew cask or official download | winget or official download | `code --version` | https://code.visualstudio.com/download | command |
| `cursor` | no | editor | Official Cursor download | Official Cursor download | `cursor --version` | https://cursor.com/download | manual-step - desktop download flow is user-facing |
| `python_language_support` | no | editor | Editor extension install | Editor extension install | `code --list-extensions` check | https://code.visualstudio.com/docs/languages/python | command |
| `tableau` | no | research-tools | Official Tableau download | Official Tableau download | application/binary exists | https://www.tableau.com/products/desktop-free/download / https://www.tableau.com/support/releases | manual-step - forms and licensing must not be bypassed |
| `academic_research_skills` | no | skills | Plugin marketplace source | Plugin marketplace source | skill/plugin directory exists | https://github.com/imbad0202/academic-research-skills | manual-step - installed through Claude plugin commands |
| `chrome_devtools_mcp` | no | mcp | Explain only; do not write config in v1 | Explain only; do not write config in v1 | `npx chrome-devtools-mcp@latest --version` | https://github.com/ChromeDevTools/chrome-devtools-mcp / https://developer.chrome.com/docs/devtools/agents/get-started | manual-step - v1 records explained/decide-later only |
| `crawl4ai_mcp` | no | mcp | Explain only; do not write config in v1 | Explain only; do not write config in v1 | Python import check after user install | https://github.com/unclecode/crawl4ai / https://docs.crawl4ai.com/ | manual-step - no default MCP config in v1 |
| `hooks` | no | safety | Explain only; do not install in v1 | Explain only; do not install in v1 | project config check after user action | https://code.claude.com/docs/en/settings | manual-step - hooks are explained, not installed |

## Command Snippets

```sh
# git
brew install git
winget install --id Git.Git -e

# github_cli
brew install gh
winget install --id GitHub.cli -e

# node_lts
brew install node
winget install --id OpenJS.NodeJS.LTS -e

# python3
brew install python
winget install --id Python.Python.3 -e

# uv
curl -LsSf https://astral.sh/uv/install.sh | sh
powershell -ExecutionPolicy ByPass -c "irm https://astral.sh/uv/install.ps1 | iex"

# ripgrep
brew install ripgrep
winget install --id BurntSushi.ripgrep.MSVC -e

# fd
brew install fd
winget install --id sharkdp.fd -e

# jq
brew install jq
winget install --id jqlang.jq -e

# pandoc
brew install pandoc
winget install --id JohnMacFarlane.Pandoc -e

# codex_cli
curl -fsSL https://chatgpt.com/codex/install.sh | sh
powershell -ExecutionPolicy ByPass -c "irm https://chatgpt.com/codex/install.ps1 | iex"

# vscode
brew install --cask visual-studio-code
winget install --id Microsoft.VisualStudioCode -e

# python_language_support
code --install-extension ms-python.python
```
