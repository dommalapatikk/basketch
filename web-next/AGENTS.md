<!-- BEGIN:nextjs-agent-rules -->
# This is NOT the Next.js you know

This version has breaking changes — APIs, conventions, and file structure may all differ from your training data. Read the relevant guide in `node_modules/next/dist/docs/` before writing any code. Heed deprecation notices.
<!-- END:nextjs-agent-rules -->

## 404 / build-only behaviour (ADR-002, `docs/adr-002-404-handling-under-cache-components.md`)

- **Never verify build-only behaviour (PPR, prerender caching, `cacheComponents`) against
  `next dev`.** It doesn't build PPR fallback shells, so a whole bug class is invisible
  there. Use `npm run e2e:prod` (forces `next build && next start`).
- **A dynamic segment that can 404 must enumerate its valid values in
  `generateStaticParams`** and be covered by `e2e/404-structural.spec.ts` (T2) /
  `scripts/check-404-build-artifacts.mjs` (T4) before merge — an unenumerated value gets a
  fallback shell under `cacheComponents`, and a `notFound()` thrown inside it can cache a
  document with permanently dangling content.
- **Parse a route param once, at the boundary, into a typed value** (see
  `src/i18n/parse-locale.ts`) — never carry a raw `string` downstream and trust it later.
- **A skipped acceptance test needs an owner and an expiry** in the skip's own comment. An
  indefinitely-skipped test is not a guard.

## Website rules (moved from the root `CLAUDE.md` on 2026-12-17; they load only when working in `web-next/`)

- **Supabase queries stay in the server data layer** (`src/server/data/`, `supabase-provider.ts` is the anti-corruption
  layer) — components never call `supabase.from()`. The website reads only with the anon key.
- **Three states always:** loading, error, success — every data-fetching component.
- **A deal is "in effect" when `valid_from ≤ today ≤ valid_to`, using the Zurich calendar date** — not UTC
  (`src/lib/domain/validity.ts`: `todayInZurich`, `isInEffect`). `.gte('valid_to', today)` on every deal query remains the
  safety net that keeps expired rows out at the source, but it is only half the rule: a not-yet-started deal (a flyer fetched
  before its own start date) still passes it. Such a deal is still SHOWN, with a "from `<weekday> <date>`" label — it is just
  excluded from the category verdict and can never wear the "Cheapest" tag (`server/verdict/algorithm.ts` `votesInVerdict`).
- Do NOT omit the date filter safety net (`.gte('valid_to', today)`) on deal queries.
- Do NOT treat `.gte('valid_to', today)` as the whole date rule — a not-yet-started deal must still be shown with its "from"
  label, but excluded from the category verdict and never labelled "Cheapest"; the same "listed but does not vote" rule applies
  to a member-only price.
- Do NOT read the clock (`todayInZurich()`, `Date.now()`) inside a `'use cache'` function — pass the Zurich date in as an
  argument so it is part of the cache key (`docs/decisions/2026-09-27-deals-cache-keyed-by-zurich-date.md`).
- Do NOT hardcode store brand hexes — import from `src/lib/store-tokens.ts` (`STORE_BRAND`). Brand colour is never a background.
- Do NOT put `SUPABASE_SERVICE_ROLE_KEY` anywhere in `web-next/` (blocked by `.claude/hooks/guard-service-key.sh`).
