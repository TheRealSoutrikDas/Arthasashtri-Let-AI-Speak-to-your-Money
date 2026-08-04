# Arthasashtri — Let AI Speak to Your Money

A multi-agent financial co-pilot built on **Google's Agent Development Kit (ADK)** and the **Agent2Agent (A2A) protocol**. A central host agent decomposes a user's financial question and delegates it to a fleet of independent, separately-deployed specialist agents — receipt parsing, market analysis, investment planning, risk scoring, and a compliance auditor that grades the other agents' outputs.

> **Finalist — Google Agentic AI Day Hackathon**

---

## Table of contents

- [Why](#why)
- [Architecture](#architecture)
- [The agents](#the-agents)
- [Tech stack](#tech-stack)
- [Getting started](#getting-started)
- [Configuration](#configuration)
- [Running the stack](#running-the-stack)
- [Repository layout](#repository-layout)
- [How A2A registration works](#how-a2a-registration-works)
- [Known limitations](#known-limitations)
- [Disclaimer](#disclaimer)
- [License](#license)

---

## Why

Personal finance tooling tends to be either a dumb ledger or a black-box robo-advisor. Arthasashtri splits the problem across specialists that each do one thing well, then makes them talk to each other over an open protocol rather than living inside a single monolithic prompt.

The design goal was **auditability**: every agent's output passes through a Compliance & Security Agent that validates source trustworthiness and emits a trust report, so a recommendation can be traced back to what produced it.

## Architecture

![Architecture](docs/architecture.png)

The editable source is [`docs/architecture.drawio`](docs/architecture.drawio) — open with [draw.io](https://app.diagrams.net). Page 1 is this overview; page 2 details the sub-agent pipelines and the registration handshake.

## The agents

| Agent | Port | What it does |
|---|---|---|
| **Host Agent** | 8080 | Orchestrator. Maintains the agent registry, decomposes requests, delegates over A2A, streams results back to the frontend. |
| **Comprehensive Receipt Agent** | 8082 | Parses digital payment receipts (GPay, PhonePe, Paytm, UPI, bank apps). Extracts merchant, amount, timestamps, and transaction IDs, then layers on spending category and behavioural insights. |
| **Compliance & Security Agent (CSA)** | 8083 | Audits other agents' outputs. Validates source trustworthiness against known-good domains, verifies financial rule compliance, and emits a structured trust report. |
| **Smart Financial Advisor** | 8084 | Predictive and market analysis. Grounds recommendations in live Google Search results and 10–15 year historical trends against the user's financial profile. |
| **Risk Analyzer Agent** | 8085 | Evaluates a stock/ETF/REIT and returns an Invest/Skip call with justifications. Sequential pipeline: `risk_agent` (Gemini 2.5 Pro, fed by TwelveData / yFinance / FMP) → `risk_output_normalizer` (Gemini 2.0 Flash) which coerces the result into the A2A `RiskAnalysis` schema. |
| **Investment Planner Agent** | 8086 | Six-stage sequential pipeline: user detail extraction → web search for opportunities → capital allocation → portfolio optimisation (Modern Portfolio Theory) → review against goals → output normalisation. |
| **Fi Money Agent** | 8090 | Connects to the Fi Money MCP server to pull the user's actual account data as tool calls. |

## Tech stack

**Backend** — Python 3.13, [`google-adk`](https://google.github.io/adk-docs/), [`a2a-sdk`](https://github.com/google/A2A), FastAPI, Starlette, `uv` for dependency management, Docker Compose.

**Models** — Gemini 2.0 Flash (orchestration, normalisation, extraction), Gemini 2.5 Pro (risk reasoning).

**Frontend** — React 19, TypeScript, Vite 6, Recharts, Firebase Auth.

**External data** — Fi Money MCP, TwelveData, Financial Modeling Prep, yFinance, Google Search grounding.

## Getting started

### Prerequisites

- Python 3.13+ and [`uv`](https://docs.astral.sh/uv/getting-started/installation/)
- Node.js 20+
- Docker + Docker Compose (optional, for the containerised path)
- A Google AI Studio API key, and keys for TwelveData / FMP if you want the risk and planner agents to hit live market data

### Clone and configure

```bash
git clone https://github.com/<your-username>/arthasashtri.git
cd arthasashtri
```

Every agent directory and `host_agent/` needs its own `.env`. Copy the template into each:

```bash
for d in host_agent agents/*/; do cp .env.example "$d/.env"; done
```

Then fill in your keys. See [Configuration](#configuration) for which agent needs what.

## Configuration

| Variable | Needed by | Notes |
|---|---|---|
| `GOOGLE_API_KEY` | all agents + host | From [Google AI Studio](https://aistudio.google.com/apikey). Not required if `GOOGLE_GENAI_USE_VERTEXAI=TRUE`. |
| `GOOGLE_GENAI_USE_VERTEXAI` | all agents + host | `FALSE` to use the AI Studio API key path; `TRUE` to authenticate via Vertex AI ADC instead. |
| `TD_API_KEY` | `risk_analyzer_agent`, `investment_planner_agent` | [TwelveData](https://twelvedata.com/) market data. |
| `FMP_API_KEY` | `risk_analyzer_agent`, `investment_planner_agent` | [Financial Modeling Prep](https://site.financialmodelingprep.com/) fundamentals. |
| `FI_API_KEY` | `risk_analyzer_agent` | Fi Money API access. |

Frontend (`frontend/.env.local`):

| Variable | Notes |
|---|---|
| `GEMINI_API_KEY` | Used by the in-browser chat. See the security note under [Known limitations](#known-limitations). |
| `REACT_APP_BACKEND_URL` | Host agent URL. Defaults to `http://localhost:8080`. |

Firebase credentials go in `frontend/firebase.config.ts` — replace the placeholder strings with your project's config from the Firebase console.

## Running the stack

### Docker Compose

```bash
docker compose up --build
```

Brings up the host agent and all six specialists. Agents still need to register themselves with the host — see [below](#how-a2a-registration-works).

### Locally, all at once

**Windows (PowerShell):**

```powershell
./run.ps1
```

Launches every agent in its own window, waits for the host agent's health check, then registers each one.

**macOS / Linux:**

```bash
./run.sh
```

### Locally, one agent at a time

```bash
cd agents/risk_analyzer_agent
uv sync
uv run __main__.py --host localhost --port 8085
```

### Frontend

```bash
cd frontend
npm install
npm run dev
```

Opens on `http://localhost:5173`.

## Repository layout

```
.
├── agents/
│   ├── ComprehensiveReceiptAgent/
│   ├── CSAgent/
│   ├── FiMoneyAgent/
│   ├── SmartFinancialAdvisorAgent/
│   ├── investment_planner_agent/
│   │   └── subagent/          # user_details, web_search, allocation,
│   │                          # portfolio_optimizer, review, output
│   └── risk_analyzer_agent/
│       └── subagent/          # analyser, normalized_output
├── host_agent/
│   ├── host_agent.py          # orchestration + delegation logic
│   ├── host_manager.py        # conversation and task state
│   ├── remote_agent_connections.py
│   ├── server.py              # FastAPI routes
│   └── utils/agent_card.py
├── frontend/
│   ├── components/
│   └── services/              # gemini, conversation, memory
├── docs/
│   ├── architecture.svg
│   └── architecture.drawio
├── docker-compose.yml
└── run.ps1 / run.sh
```

Every agent follows the same four-file A2A shape:

- `agent.py` — the ADK agent definition, instructions, and tools
- `agent_executor.py` — bridges the ADK runner to the A2A task lifecycle
- `__main__.py` — declares the Agent Card and serves it over A2A
- `Dockerfile` / `pyproject.toml`

## How A2A registration works

The host agent starts with an empty registry. Agents are added by POSTing to it:

```bash
curl -X POST http://localhost:8080/agent/register \
  -H "Content-Type: application/json" \
  -d '{"id":"101","jsonrpc":"2.0","method":"agent/register","params":"localhost:8085"}'
```

The host then fetches that agent's card, reads its declared skills, and adds it to the pool it can delegate to. `run.ps1` / `run.sh` do this automatically for all six. Under Docker Compose, use the container service names instead of `localhost` (e.g. `ra-agent:8085`).

## Known limitations

These are honest gaps rather than hidden bugs — flagged here so nobody deploys this expecting production hardening.

- **The frontend Gemini key is bundled into the client build.** Vite inlines `GEMINI_API_KEY` at build time, so anyone can read it out of the shipped JavaScript. Fine for local development; proxy the call through the host agent before deploying anywhere public.
- **`SmartFinancialAdvisorAgent` uses a hardcoded financial profile** (`USER_FINANCIAL_DATA` in `agent.py`) rather than pulling from the Fi Money agent. Demo scaffolding from the hackathon build.
- **CORS defaults to localhost only.** Set `ALLOWED_ORIGINS` (comma-separated) on the host agent when deploying anywhere else.
- **Session, memory, and artifact services are all in-memory.** State is lost on restart and doesn't survive horizontal scaling.
- **No test suite.**

## Disclaimer

This project is a technical demonstration of multi-agent orchestration. It is **not** financial advice, and it is not a registered advisory service. Outputs are generated by language models and can be wrong. Do not make investment decisions based on them.

## License

[MIT](LICENSE)
