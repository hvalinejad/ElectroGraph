# ElectroGraph

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

[فارسی](README-fa.md) · English

An interactive, bilingual electronics knowledge graph for Windows. Explore mathematical dependencies, conceptual connections and documented historical relationships between electronics formulas on a single circular map. The application uses **Neo4j Embedded** for graph queries and the official **Gephi Toolkit** for network layout analysis, with a portable local server and offline LaTeX rendering.

## Features

- 165 formulas across 12 electronics domains, with 289 typed formula-to-formula relationships.
- One circular graph; selecting a formula highlights related nodes without navigating into a separate graph.
- Full LaTeX expressions rendered as precomputed MathJax SVG; no runtime CDN or math library download.
- Persian (RTL) and English (LTR), Vazirmatn when the portable font assets are prepared, light/dark themes, zoom, pan, animated transitions and fullscreen.
- Single-screen dashboard, collapsible panels, formula search, library, historical timeline, scientific reference links and shortest-path explorer.
- Engine selection, real engine self-tests, GEXF import/export and JSON export.
- Local CMD logging and persistent diagnostic logs.

## Dataset

| Relation | Count | Meaning |
| --- | ---: | --- |
| `CONCEPT` | 148 | Conceptual connection |
| `DERIVATION` | 136 | Mathematical dependency |
| `HISTORICAL` | 5 | Recorded historical relationship |
| Total | 289 | Formula-to-formula edges |

The 12 categories span circuit fundamentals, passive components, AC, analog electronics, semiconductors, electromagnetism, power electronics, digital electronics, signal processing, RF, control and measurement. This is a curated educational dataset, not an exhaustive or independently peer-reviewed encyclopedia. Mathematical dependency does not establish historical chronology. Source links are stored in the dataset; external reference pages require internet access.

## Quick start (Windows x64)

**This repository is the source and offline-package builder, not the prebuilt binary runtime.** The first preparation needs internet access (or the official archives and their checksum files in `downloads/`). No Docker, installed JDK, Neo4j service, Gephi Desktop, Python or Node.js is required for end-user execution.

1. Download or clone the repository into a writable folder.
2. Double-click `Prepare-Offline-Package.bat` once. It downloads the pinned official distributions, verifies archive checksums, extracts a portable JDK and Neo4j, compiles both Java adapters, runs engine smoke tests and obtains the Persian font assets.
3. After successful preparation, keep `runtime/` beside `ElectroGraph-Portable.bat`. A complete offline ZIP is also created in the parent directory. Extract that ZIP on another compatible Windows x64 computer for offline use.
4. Double-click `ElectroGraph-Portable.bat`. The default browser opens the loopback dashboard (normally `http://127.0.0.1:8765/`; see CMD for the actual port). Keep the CMD window open.
5. Select Neo4j or Gephi in the engine bar. Use **Test engines** to check their availability. Preview is explicitly labeled and is not a substitute for a real engine test.

Run from PowerShell to request startup tests:

```powershell
.\ElectroGraph-Portable.bat --test
```

The launcher uses built-in Windows PowerShell 5.1 and a browser. Runtime binaries stay in the local project folder; no PATH changes or system-wide service installation are required. The server binds to loopback only; it is not intended for public web hosting.

## How the engines work

| Component | Pinned dependency | Purpose |
| --- | --- | --- |
| Java | Eclipse Temurin JDK 21.0.8+9, Windows x64 | Portable Java runtime and compiler |
| Neo4j | Community 5.26.35 | Embedded property graph, Cypher queries and shortest paths |
| Gephi | Toolkit 0.11.3 | Official Graph API and ForceAtlas2 layout |
| MathJax | 3.2.2 (build time) | LaTeX-to-SVG cache generation |
| Vazirmatn | 33.003 | Persian web font |

Neo4j creates a temporary local database, seeds `Formula` and `Category` nodes and typed relationships from `graph.json`, and communicates through a private JSON stdin/stdout protocol with the PowerShell launcher. It does not need a Bolt server. The dashboard can retrieve the graph and request a Cypher shortest path through local HTTP endpoints.

Gephi builds a directed typed multigraph, runs the actual ForceAtlas2 algorithm for 300 iterations and exports the resulting coordinates in GEXF. The UI maps the layout's angular ordering onto its readable circular sectors; the displayed circular graph is not a raw ForceAtlas2 plot. Neo4j and Gephi serve different purposes and neither is emulated under its name.

The preview mode uses embedded data if the official runtime is unavailable; it does not mark unavailable engines as passing.

## Verification and diagnostics

A Windows preparation run reported successful official-engine tests: Neo4j returned 165 formulas, 289 formula relationships, 12 categories and a three-hop Cypher path; Gephi reported 165 nodes, 289 edges, 300 ForceAtlas2 iterations and 165 exported positions. The preparation ZIP was created successfully. The Gephi run emitted a Java module-access warning; the launcher and preparation script include `--add-opens=java.base/java.net=ALL-UNNAMED` to address it. Live Neo4j availability in the dashboard was not confirmed after the shared-state launcher correction. The preparation tests alone do not prove live browser integration.

Preparation logs are in `prepare-logs/`. Runtime logs are shown in CMD and saved under `%LOCALAPPDATA%\ElectroGraph\logs` when possible. If preparation says `runtime already exists`, do not delete the runtime: use the launcher instead. To deliberately rebuild, stop the application and rename the existing runtime first. Keep `downloads/` to reuse verified archives.

When the dashboard reports Neo4j unavailable, run the launcher with `--test` and inspect the startup log. If running, check the actual port from CMD, for example:

```powershell
Invoke-RestMethod http://127.0.0.1:8765/api/health
```

A successful preparation does not imply a successful live connection. Do not treat preview data as a database test.

## Source layout

```text
ElectroGraph-Portable.bat       # generated standalone launcher + UI payload
Prepare-Offline-Package.bat    # Windows dependency preparation
source/
  launcher.ps1                 # loopback server and engine communication
  prepare-runtime.ps1          # downloads, validation, compilation, tests, ZIP
  static/                     # dashboard HTML, CSS, JS, cached SVG equations
  data/                       # formula records, LaTeX and graph JSON
  neo4j/NeoBridge.java         # official Neo4j adapter
  gephi/GephiBridge.java        # official Gephi adapter
  gephi/graph.gexf              # graph exchange seed
  math/render_math.cjs          # MathJax rendering at development time
  build_data.py                # dataset generator
  build_bat.py                 # launcher and GEXF generator
  tests/dashboard_smoke.py     # browser smoke test (simulated unavailable engines)
```

## Development

Python is needed only for development scripts. After editing data, regenerate the data and the LaTeX SVG cache before rebuilding the launcher. Node.js and `mathjax-full@3.2.2` are needed only to regenerate the cache. Use `source/build_bat.py` to rebuild the BAT and GEXF. The browser test requires Python Playwright and Chromium (set `CHROMIUM_PATH` to its executable). It deliberately simulates unavailable engines and does not replace the real Windows preparation tests.

```sh
python source/build_data.py
npm install --no-save mathjax-full@3.2.2
node source/math/render_math.cjs
python source/build_bat.py
```

## References and distribution

- [Neo4j embedded Java API](https://neo4j.com/docs/java-reference/current/java-embedded/setup/)
- [Gephi Toolkit](https://gephi.org/toolkit/)
- [Eclipse Temurin](https://adoptium.net/)
- [MathJax](https://www.mathjax.org/)
- [Vazirmatn](https://github.com/rastikerdar/vazirmatn)

Runtime archives, binaries, logs, personal reports and secrets are excluded from Git. Third-party components remain subject to their own licenses; the builder retains distribution license files and obtains the Vazirmatn OFL text. The MathJax license is included in `source/math/`. Review distribution terms before publishing a binary release.

## License

ElectroGraph's original source code and project-owned documentation are licensed under the [MIT License](LICENSE) (SPDX: `MIT`). Copyright (c) 2026 Hamid Valinejad Jalili.

Third-party components, including Neo4j, Gephi Toolkit, Eclipse Temurin/OpenJDK, MathJax and Vazirmatn, retain their respective licenses. The MIT license does not relicense these components or third-party assets. Preserve their license and notice files and satisfy applicable redistribution obligations when publishing an offline binary package.
