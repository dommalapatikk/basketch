# basketch -- Project Instructions for Claude Code

Swiss grocery deal comparison across **seven retailers** — Migros, Coop, LIDL, ALDI, Denner, SPAR, Volg — routing each item to its cheapest store and producing a forwardable shopping list.
Built with Next.js 16 (frontend, in `web-next/`), TypeScript + one Python OCR step (pipeline), Supabase (database), Vercel (hosting).
The legacy React + Vite frontend has been archived to `archive/web-vite/` — see `archive/web-vite/RETIRED.md`. Do not modify.
Design method is **domain-driven**, development is **test-driven**, structure is **modular**. Offers come direct from each
retailer except Coop (via aktionis.ch, deliberately — see `pipeline/CLAUDE.md`).

**Where the rules live (2026-12-17):** this file = rules for every session and agent. Folder rules load only when Claude works
in that folder: **`pipeline/CLAUDE.md`** (collection module, DDD + invariants, TDD, pipeline pitfalls, build history) and
**`web-next/AGENTS.md`** via `web-next/CLAUDE.md` (Next.js 16 rules, server data layer, Zurich date rule, website pitfalls).
Hard rules are hooks in `.claude/hooks/`.

## Folder Structure (Flat -- No npm Workspaces)

```
basketch/
├── pipeline/              # Data pipeline (TS + Python OCR). Own package.json. Rules: pipeline/CLAUDE.md
│   ├── collection/        # domain/ application/ infrastructure/<retailer>/ __fixtures__/
│   ├── transformation/    # classification (cache → Gemini → OpenRouter judge), alerts, spend ledger
│   ├── product-metadata.ts # Brand/quantity/organic extraction (pure function)
│   ├── product-resolve.ts # Product identity resolution (find/create in products table)
│   ├── categorize.ts      # Category + sub-category assignment
│   ├── store.ts           # Supabase upsert + logPipelineRun
│   └── run.ts             # Pipeline entry point
├── web-next/              # Next.js 16 frontend (LIVE at basketch.vercel.app). Own package.json. Rules: web-next/AGENTS.md
│   └── src/
│       ├── app/[locale]/  # App Router pages, layouts, route handlers
│       ├── components/    # DealCard, FilterRail, FilterSheet, BottomBar, IconHeading, etc.
│       ├── lib/           # filters.ts, types.ts, store-tokens.ts, sub-category-labels.ts
│       └── server/        # data/snapshot.ts (use cache), data/filter-deals.ts, verdict/algorithm.ts
├── archive/web-vite/      # RETIRED legacy Vite frontend — do not modify
├── shared/                # Shared types. HAS its own package.json + vitest suite.
│   ├── types.ts           # All types + BROWSE_CATEGORIES constant
│   └── category-rules.ts  # Category + sub-category keyword rules
├── supabase/migrations/   # SQL migrations — README.md has apply order + access model
├── docs/                  # PM + architecture documentation; docs/runbooks/ for operations
└── .github/workflows/     # pipeline.yml (Mon/Tue/Thu 05:00 UTC), ci.yml (PR checks)
```

Import shared types with a **relative path**: `import { Deal } from '../shared/types'`

> ⚠️ The `@shared/*` tsconfig alias resolves for `tsc` but **not at runtime** under `tsx` or
> `vitest`, so an aliased import type-checks and then fails when the pipeline actually runs.
> Every existing pipeline module uses relative paths. Keep the alias for editor tooling; do not
> rely on it in code that executes.

## Naming Conventions

| Thing | Convention | Example |
|-------|-----------|---------|
| TS modules | kebab-case | `category-rules.ts` |
| React components | PascalCase | `VerdictBanner.tsx` |
| Tests | source + `.test` | `categorize.test.ts` |
| Python files | snake_case | `test_ocr.py` |
| Variables, functions | camelCase (TS), snake_case (Python) | `fetchDennerOffers`, `fetch_coop_deals` |
| Types, interfaces | PascalCase | `UnifiedDeal`, `CategoryVerdict` |
| Constants | UPPER_SNAKE_CASE | `CATEGORY_RULES`, `TIE_THRESHOLD` |
| Aggregate / value object | PascalCase, singular | `Offer`, `Money`, `CropRegion` |
| Port | PascalCase noun, no `I` prefix | `OfferSource` |
| Adapter | `<Source><Mechanism>Source` | `DennerApiSource`, `CoopFlyerSource` |

Named exports only (no default exports, except where the Next.js router requires them: `page.tsx`, `layout.tsx`, `route.ts`).
Union types over enums.

## Key Coding Patterns

- **TypeScript strict mode** always on. 2-space indent, single quotes, no semicolons.
- **One component per file.** No barrel files. Import directly.
- **A deal is "in effect" when `valid_from ≤ today ≤ valid_to`, using the Zurich calendar date** — not UTC. A not-yet-started
  or member-only deal is shown but does not vote in the category verdict and never wears "Cheapest" (detail: `web-next/AGENTS.md`).
- **Pipeline sources never throw and empty is not success** (detail: `pipeline/CLAUDE.md`).
- **Store brand colours are DATA, not UI** — dot, pill and 3px rail only, **never as backgrounds**. Canonical values live in
  `web-next/src/lib/store-tokens.ts` (`STORE_BRAND`); do not hardcode hexes elsewhere.
- **WCAG 2.1 AA:** 44px touch targets, focus-visible rings, semantic HTML, no colour-only information.
- **Languages:** German (default) and English (`next-intl`). French and Italian are deferred (PRD §8).

## Testing Commands

```bash
# Pipeline TypeScript tests
cd pipeline && npm test          # vitest run

# Shared types + taxonomy tests -- SEPARATE SUITE, easy to forget
cd shared && npx vitest run      # neither pipeline nor web-next runs these

# Frontend tests
cd web-next && npm test          # vitest run

# Frontend lint
cd web-next && npm run lint      # biome check .

# Python OCR step
python -m pytest pipeline/collection/infrastructure/migros/test_ocr.py

# Type-check without emitting -- run each from ITS OWN folder, via ITS OWN binary
cd pipeline  && ./node_modules/.bin/tsc --noEmit -p tsconfig.json
cd web-next  && ./node_modules/.bin/tsc --noEmit -p tsconfig.json

# Build-only behaviour (PPR, 404s, caching) -- never judge it on `next dev`
cd web-next && npm run e2e:prod
```

> ⚠️ **Do NOT type-check with `npx tsc` from the repo root.** There is no root `node_modules` (flat layout, no workspaces), so
> `npx` downloads an unrelated package that prints "This is not the tsc command you are looking for" and exits — printing
> nothing that looks like a type error. A reviewer who sees no errors has verified **nothing**; `vitest` does not type-check.
> Never pipe `tsc` through anything that swallows the exit code (`| tail` keeps `tail`'s status — use `${PIPESTATUS[0]}`).
> **Enforced since 2026-12-17** by `.claude/hooks/guard-typecheck.sh` (blocks root `npx tsc` and piped `tsc`; `cd web-next &&
> npx tsc --noEmit`, as CI runs it, still passes). The builder agent also cannot finish while its folder's tests or type check
> fail (`.claude/hooks/builder-verify.sh`).

## Environment Variables

| Variable | Where | Secret? |
|----------|-------|---------|
| `SUPABASE_URL` | Pipeline (GH secrets) | No |
| `SUPABASE_SERVICE_ROLE_KEY` | Pipeline (GH secrets) | YES -- never in frontend |
| `GOOGLE_AI_API_KEY` | Pipeline (GH secrets) — Gemini free tier | YES |
| `OPENROUTER_API_KEY` | Pipeline (GH secrets) — judge, USD 5/month cap | YES |
| `WEB_REVALIDATE_URL` / `WEB_REVALIDATE_SECRET` | Pipeline (GH secrets) | YES |
| `HEALTHCHECK_PING_URL` | Pipeline (GH secrets) — dead-man switch | YES |
| `NEXT_PUBLIC_SUPABASE_URL` | Frontend | No |
| `NEXT_PUBLIC_SUPABASE_ANON_KEY` | Frontend | No (read-only via RLS) |
| `NEXT_PUBLIC_SITE_URL` | Frontend | No |
| `REVALIDATE_SECRET` | Frontend (server only; guards `/api/revalidate`) | YES |
| `NEXT_PUBLIC_SENTRY_DSN`, `NEXT_PUBLIC_POSTHOG_KEY` | Frontend (reserved, unused) | No |

Template: `.env.example`.

## Legal Constraints (binding — see `docs/data-source-research-2026-09-07.md`)

- **Never circumvent a technical protection measure.** This is the explicit condition in the 2023 Swiss Federal Supreme Court rulings. Do **not** revive `migros-api-wrapper` (its TLS-1.3 pinning defeats a 403 wall) and do **not** attempt to get past Coop's DataDome. If an honest client is blocked, that is a refusal — use the retailer's openly served flyer instead.
- **Do not fetch** `migros.ch/de/offers/instore/`, `*/offers/coupons/` or `*/promotion/` — robots.txt disallows them and the terms name web crawlers explicitly.
- **Never copy product photographs.** Art. 2 Abs. 3bis URG protects Swiss product photos by default. Store `{pageImageUrl, x, y, w, h}` and crop in the browser via CSS. The image is fetched by the visitor from the retailer; it is never reproduced on basketch infrastructure.
- **Price comparisons must be objectively correct** (Art. 3(1)(e) UWG). Show the validity window, expire aggressively, never imply exhaustiveness, and **always label member-only prices** (Lidl Plus, Supercard, Cumulus).
- **Filter personal data at parse time** — reviews, usernames, named staff.
- **Don't slow the source** (`docs/data-source-research-2026-09-07.md`, Tier 1 point 3, where "one fetch per store per week" was the safe example). The pipeline makes up to **three scheduled collections a week** (Mon/Tue/Thu, `pipeline.yml`), each fetching every store's weekly flyer once — PM decision 2026-12-17: this is fine. Do not add dispatch storms (see the comment in `pipeline.yml`). Honest user agent with contact address.
- **One paid service, capped; everything else free.** GitHub Actions free tier, Supabase free 500 MB, Vercel Hobby, and Gemini on the **free tier** (the Google project behind `GOOGLE_AI_API_KEY` must have **no billing account**). The **only** paid dependency is **OpenRouter** (`openai/gpt-5-nano`, the classification *judge*), approved by the PM on **2026-09-15**, capped at **USD 5 per month**. The cap is enforced three ways: (1) the CI key's own OpenRouter credit limit with a **monthly** reset and auto top-up off — a PM-owned setting the code reads at run start and refuses to spend without, including refusing a limit that resets on any other cadence (a USD 5 *daily* limit would permit ~USD 150 a month); (2) `SpendLedger` in `transformation/domain/spend.ts` reserves a call's worst-case cost before it is made and settles the actual cost after, so an unknown outcome is charged at the worst case, never at zero; (3) every paid call sends an explicit `max_tokens`. If the allowance cannot be read, the run continues **without the judge** rather than guessing (AP-10). Adding a paid service, or raising the cap, is a PM decision recorded in an ADR. **No paid unblocking proxy, ever** — that is a legal line, not a budget one (see "Never circumvent" above).

## Universal Resolution Loop

**Every agent follows the same closed loop.** No fire-and-forget. No findings ignored.

```
Creator produces work ──→ Challenger/Reviewer reviews ──→ Findings
                                                             │
                              For EACH finding:
                              │
                 Creator ACCEPTS ──→ Fix and re-submit ──→ Re-reviewed (only fixed items)
                 Creator DISAGREES ──→ ESCALATE to PM (human) ──→ PM decides
                 Both AGREE to discard ──→ Documented and closed
                              │
                 Loop until zero open findings ──→ Proceed to next step
```

**Rules:**
- Zero open findings before proceeding to the next phase
- Re-reviews check ONLY the fixed items, not the entire work
- **Tech Lead decides** technical disagreements (code, architecture, testing, performance)
- **PM decides** product disagreements (scope, UX, features, priorities)
- When Tech Lead and PM disagree, **PM has final call** (product owner)
- All decisions (accept, override, discard) are documented with reasoning
- Flags are tracked but don't block — they carry forward as known concerns

**Who reviews whom:** builder → code-reviewer (Tech Lead breaks ties) · architect → architect-challenger · designer →
design-challenger · release → quality-gate (vp-product, vp-design, vp-engineering) · devops/sre/guide setups → PM (guided by
`guide`). Each agent file states only its own place in this loop.

## AC/DC Development Workflow

Every module follows this loop:

```
GUIDE    -> Read CLAUDE.md + the folder's rules (pipeline/CLAUDE.md or web-next/AGENTS.md) + the design docs it names
GENERATE -> Build ONE module or fix at a time, tests first
VERIFY   -> Self-check 4 gates: compiles, tests pass, standards, architecture (docs/builder-checklist.md)
         -> Then invoke code-reviewer agent for independent review
SOLVE    -> Fix issues from review (accept/disagree/escalate per finding)
VERIFY   -> Code reviewer re-checks ONLY fixed items -> loop until zero open findings
NEXT     -> Move to next module
```

The original 10-step collection build order is complete (history in `pipeline/CLAUDE.md`).

## Common Pitfalls

- Do NOT use npm workspaces. Each folder has its own package.json. Install separately.
- Do NOT put `SUPABASE_SERVICE_ROLE_KEY` in frontend code. It grants full write access. (`.claude/hooks/guard-service-key.sh` blocks any write to `web-next/` that mentions it.)
- Do NOT create barrel files (index.ts re-exports). Import from the source file directly.
- Do NOT skip the code-reviewer agent after building a module.
- Do NOT duplicate types from `shared/types.ts`. Import them.
- Do NOT hardcode store brand hexes — import from `store-tokens.ts`. Brand colour is never a background.
- Do NOT push to `main`: it is branch-protected; changes go through a PR (CI + SonarQube gate). A dispatch of `pipeline.yml`
  re-collects all seven retailers — only with PM approval.
- Pipeline-only and website-only pitfalls: `pipeline/CLAUDE.md`, `web-next/AGENTS.md`.

## Agent Invocation Guide

basketch has **19 agents** in `.claude/agents/`. Ask for one by name ("use the builder agent"); `/agents` lists and edits them.
(Requires Claude Code to have been launched from the basketch folder, otherwise project agents do not register. Agent files are
read at session start: restart Claude Code after changing them.) Agent prompts hold only role-specific rules; shared rules are here.

| Agent | Model | When to use | What it does |
|-------|-------|------------|--------------|
| `guide` | sonnet | Setup, deployment, troubleshooting | Git, Supabase, Vercel — plain English, numbered steps |
| `architect` | **opus** | Before a new module or a structural change | Designs the change (`docs/design/`), keeps `docs/technical-architecture.md` current for what ships |
| `architect-challenger` | **opus** | After architect | Red-teams the design. Confirmed/Weakened/Rejected verdicts |
| `code-standards` | sonnet | When conventions drift or a new pattern appears | Maintains `docs/coding-standards.md` — proposes section updates as diffs |
| `designer` | sonnet | Before building UI | New screens and changes, consistent with the live tokens (`globals.css`, `store-tokens.ts`) |
| `design-challenger` | **opus** | After designer, before builder | Mobile stress test, state coverage, accessibility, hierarchy |
| `pm-coach` | **opus** | Product decisions, UX debates | Senior PM sparring partner |
| `analytics` | sonnet | Only when the PM asks about measurement | Cookieless measurement proposals; nothing is tracked today (PRD §10) |
| `devops` | sonnet | Build/deploy configuration | CI/CD, build scripts, deployment automation (`docs/runbooks/`) |
| `tech-lead` | **opus** | Technical decisions, disagreements | Decides HOW it's built. Resolves Builder vs Reviewer |
| `builder` | sonnet | When building a module or fix | Production code, tests first, cannot finish with failing tests |
| `code-reviewer` | **opus** | After builder finishes | Standards, architecture, DDD violations, tests, security |
| `qa-tester` | sonnet | After builder, before release | Exploratory testing against real data. Evidence, not assertions |
| `sre` | sonnet | After deployment, ongoing | Pipeline health, data freshness, uptime (`docs/runbooks/pipeline.md`) |
| `quality-gate` | sonnet | Before every release | Orchestrates the three VP reviews. SPADE for disagreements |
| `vp-product` | **opus** | Invoked by quality-gate | User value, core job, edge cases, PRD decisions |
| `vp-design` | **opus** | Invoked by quality-gate | Brand coherence, Swiss market fit, trust, design direction |
| `vp-engineering` | **opus** | Invoked by quality-gate | Code quality, security, performance, data integrity |
| `user-researcher` | sonnet | Before/during product decisions | Interviews, usability testing, Swiss market + competitive research |

**Typical build session:**
1. Read this file + the folder rules (`pipeline/CLAUDE.md` or `web-next/AGENTS.md`)
2. Invoke `builder` with one module or fix, test first
3. Builder writes tests first, then code, self-verifies against `docs/builder-checklist.md`
4. Invoke `code-reviewer`
5. If Needs Changes: fix and re-review. If Approved: next module.

## Key Reference Files

- **Collection module design (current):** `docs/collection-module-design.md`
- **Data source research (current):** `docs/data-source-research-2026-09-07.md` — endpoints, legal position, per-field source matrix
- **Raw research evidence:** `docs/research-raw-2026-09-07/` — 11 verbatim agent reports
- Builder pre-ship checklist: `docs/builder-checklist.md`
- Architecture (v2.0, 2026-10-02): `docs/technical-architecture.md`
- Coding standards (v2.0, partly obsolete — see its status block): `docs/coding-standards.md`
- PRD (v4.0): `docs/prd.md`
- Runbooks: `docs/runbooks/pipeline.md`, `docs/runbooks/healthcheck-ping.md`
- Shared types: `shared/types.ts`
- Store brand tokens: `web-next/src/lib/store-tokens.ts`
