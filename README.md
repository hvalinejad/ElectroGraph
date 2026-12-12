# ElectroGraph — Electronics Knowledge Atlas

**Version 2.4.0** · [راهنمای فارسی](README-fa.md)

A bilingual Persian (RTL, Vazir) / English electronics formula atlas with light/dark themes, a single adaptive circular SVG knowledge graph with borderless, unabridged formula labels, formula search, domain and edge filters, a historical timeline, a formula library, shortest-path exploration and JSON export. Seed dataset: 165 formulas, 289 relationships, 12 domains, 14 dated milestone records, 11 sample derivation notes.

Select a formula to highlight direct links, upstream mathematical dependencies, downstream uses and recorded historical links, without leaving the map. All formulas stay in the graph; use Fit, Zoom to selection, or Fit highlighted to navigate. Text is displayed in full rather than truncated, but zoom is needed to read the dense overview. Sources, animated reflow, full-screen modes and reduced-motion support are included.

**Quick preview:** Open `demo.html` in a modern browser. The embedded dataset and local BFS path search work without a server; this mode does not connect to Neo4j. Vazir is fetched from a CDN, with a system fallback if offline.

**Real Neo4j:** Install Docker + Compose; copy `.env.example` to `.env`, set a unique nonempty password before first launch (keep the existing database password if upgrading), and run:

```sh
docker compose up --build -d
docker compose ps
docker compose logs -f web
```

Open `http://localhost:8000`. Neo4j Browser: `http://localhost:7474`, user `neo4j`, password from `.env`. API docs: `http://localhost:8000/docs`. All published ports are bound to localhost. Docker builds require network access; the Vazir font is installed from npm at build time, not included in this archive. `docker compose down` stops containers while keeping the database volume; `down -v` deletes it. Changing `.env` does not reset an existing Neo4j database password.

## API and graph model

- `GET /api/health`: connection state; `mode=neo4j` confirms database mode.
- `GET /api/graph`: bilingual category and formula properties and typed edges.
- `GET /api/path?start=ohm&end=buck&directed=false&kind=all`: shortest path, maximum 20 edges. `kind` may be `CONCEPT`, `DERIVATION`, `HISTORICAL` or `all`.
- `Formula` and `Category` nodes have unique IDs. Formula nodes connect through `IN_CATEGORY`, `CONCEPT` (pedagogical relation), `DERIVATION` (mathematical dependency, not a standalone proof), and `HISTORICAL` (documented influence, source URL attached). Neo4j mode uses parameterized Cypher and `shortestPath`. The local demo uses BFS. No silent fallback from a broken Neo4j connection.

## Development

Edit `data/formulas.txt` (eight pipe-separated fields) and `build_data.py` (categories, history, edge classification and derivation notes). Run `python build_data.py` and `python build_demo.py` to regenerate the JSON and HTML. Rebuild the Docker service to seed updated records. The seed uses additive MERGE operations; old records or changed edge types are not automatically deleted. Back up before removing data via Cypher.

For a Python-only server demo: create a virtual environment, `pip install -r requirements.txt`, then `python -m uvicorn app:app --reload`. Default `GRAPH_MODE=demo` can be overridden with `GRAPH_MODE=neo4j`, `NEO4J_URI`, `NEO4J_USER`, `NEO4J_PASSWORD`, `NEO4J_DATABASE` (default neo4j). To test: install `httpx` and run `python -m unittest discover -s tests -v`.

**Verification and limits:** Data validation and demo API unit tests passed. Chromium headless tested 165 complete labels and 289 edges without visible formula frames or overlapping formula hit areas in English and Persian at desktop and mobile widths, plus selection, zoom and graph fullscreen. The test used fallback fonts and embedded data. Live Docker/Neo4j execution and actual CDN font download could not be tested in the build environment. This curated educational dataset does not exhaust the field and has not undergone independent scientific peer review. Undated formulas are intentionally undated; historical milestones are not necessarily the first appearance of modern notation. Technical reading links may be domain-level references. This is a local read-only web application, not an authenticated public service. For public deployment add HTTPS, authentication/authorization, rate limits, backups, and security review.

See `README-fa.md` for detailed Persian instructions.

## Publication

This source archive is ready to commit to a public GitHub repository. See [PUBLISH-fa.md](PUBLISH-fa.md) for Windows instructions. A public source repository is not a public Neo4j deployment. No project-wide software license has been selected; the repository owner should choose one before inviting reuse or contributions. External reference links and the font dependency retain their respective terms.
