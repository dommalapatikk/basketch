# pipeline/ — rules for the data pipeline

Loaded by Claude Code whenever it works with files in `pipeline/` (moved here from the root `CLAUDE.md` on 2026-12-17 so the
web and product agents do not carry them; the root file still holds the shared rules, legal constraints and test commands).

> **Read `docs/collection-module-design.md` and `docs/data-source-research-2026-09-07.md` before touching collection code.**
> They carry every verified endpoint, the legal position, and the per-field source matrix.
> **Data sources:** offers come **direct from each retailer** for six of seven; **Coop is still collected via aktionis.ch**
> (`createCoopAktionisSource`, `pipeline/collection/infrastructure/coop/coop-aktionis-source.ts`). This is deliberate, not a
> leftover — coop.ch sits behind DataDome (root `CLAUDE.md` "Legal Constraints": an honest client is blocked there, and that is
> a refusal, not something to work around), and Coop's own epaper covers only ~11% of what aktionis carries. Decision recorded
> 2026-09-09; reconfirmed in the 2026-09-25 tech-lead cross-review (`docs/rca/2026-09-25-tech-lead-cross-review-and-plan.md` §2.6).

## Collection module (`pipeline/collection/`, modular + DDD)

Per `docs/collection-module-design.md`, the module is layered by **import direction**:

```
<module>/
  domain/          value objects, Offer aggregate, invariants, the OfferSource port
                   → imports NOTHING from infrastructure
  application/     orchestration: run a collection, assemble results
  infrastructure/  one adapter per retailer — implements domain ports
  __fixtures__/    captured real responses so tests run offline
```

## Pipeline patterns

- **Pipeline sources never throw.** They return a `CollectionResult`. **Empty is not success** — a source that normally yields
  ~200 offers returning 3 is `below-expected-yield`, a failure.
- **Pipeline flow** (`run.ts` → `run-pipeline.ts`, `docs/technical-architecture.md` §6): collect → normalise → grocery filter →
  metadata → classify (cache → tier 1 → judge → reflector) → taxonomy → resolve products → upsert + stale sweep → record run +
  alerts → revalidate → dead-man ping.
- **`discount_percent` is NOT NULL** in the database. Pipeline calculates from prices if source omits it — **but only when an
  original price genuinely exists** (see the ALDI rule below).
- **Product names normalised** before upsert (lowercase, collapse whitespace, standardise units).
- **Python PEP 8** with Ruff. 4-space indent, double quotes. Type hints on all function signatures.
- **JSON output from Python uses camelCase** to match TypeScript interfaces.

## Domain-Driven Design (approved method)

- **Aggregate:** `Offer` — one promoted product, one retailer, one validity period.
- **Value objects over primitives:** `Money`, `Discount`, `ValidityPeriod`, `CropRegion`, `PriceBasis`. A bare `number` carrying
  francs is a defect.
- **Invariants are enforced in the constructor**, never by a caller remembering to check. An invariant that only exists in a
  markdown file is a comment, not an invariant.
- **Every retailer adapter is an anti-corruption layer.** Retailer vocabulary (`insteadPriceText`, `_tracking_item_category2`,
  `prd_page`, `refiningId`) dies inside the adapter and never reaches the domain.
- **The domain layer imports no infrastructure** — no fetch, no PDF library, no Supabase. Enforced by the architecture tests
  (`pipeline/architecture.test.ts`, `pipeline/collection/domain/architecture.test.ts`), not prose — `pipeline/` has no linter
  (`docs/technical-architecture.md` §5.2).
- **Reject over-engineering.** One developer, 10–50 users, free tier. Aggregates, value objects, invariants and ACLs pay for
  themselves here. Repositories-wrapping-repositories, event buses and CQRS do not.

**The invariants:**
```
salePrice > 0
originalPrice === null  ⟺  discountPercent === null      ← the ALDI rule
originalPrice !== null  →   originalPrice > salePrice
validTo >= validFrom
ProductImage is exactly one of SourceUrl | CropRegion
PriceBasis.MemberOnly must name its programme            ← the LIDL rule
```

## Test-Driven Development (approved method)

1. **Domain first** — value objects and `Offer` invariants. Pure, no I/O, no mocks. If a domain test needs a mock, the layering
   is wrong.
2. **Port contract test** — one shared suite every adapter must pass.
3. **Adapter by adapter against captured fixtures** — offline, fast, deterministic.
4. **Regression tests named after the real defect they prevent.**

## Pipeline pitfalls

- Do NOT throw errors in pipeline source modules. Return a result — and do not treat empty as success.
- Do NOT let retailer field names into the domain layer.
- Do NOT compute a discount for ALDI when no original price is printed — both fields stay null.
- Do NOT publish a LIDL price without checking whether it is a Lidl Plus member price.
- Do NOT revive the retired direct Migros API integration (`migros-api-wrapper`) — see root `CLAUDE.md` "Legal Constraints".
- Do NOT store generated deal JSON files in git.

## Build order — COMPLETE, kept as history (checked 2026-12-17)

All seven adapters exist under `pipeline/collection/infrastructure/`; step 9 was built as the tiered classifier + OpenRouter judge
rather than a Denner-scored gate (`docs/technical-architecture.md` §5); step 10 is wired through `pipeline/composition.ts` /
`run-pipeline.ts`, and the frontend renders flyer crops (`web-next/src/components/ui/product-image.tsx`). New work follows the
AC/DC loop in the root `CLAUDE.md`, one module or fix at a time.

1. Domain — `Money`, `Discount`, `ValidityPeriod`, `PriceBasis`, `ProductImage`, `Offer` invariants
2. `OfferSource` port + shared adapter contract test
3. `DennerApiSource` — simplest, and it is the categorisation marking scheme
4. `VolgHtmlSource`
5. `CoopFlyerSource` (PDF text + bbox → CropRegion)
6. `SparFlyerSource`, `AldiFlyerSource`
7. `LidlFlyerSource` (+ member-price correction pass)
8. `MigrosFlyerSource` (page images + vision → CropRegion)
9. Categorisation model + Denner-scored accuracy gate
10. Wire into `run.ts`, update `pipeline.yml`, frontend CropRegion rendering

Runbooks for failed runs: `docs/runbooks/pipeline.md`, `docs/runbooks/healthcheck-ping.md`.
