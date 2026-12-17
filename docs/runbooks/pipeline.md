# Pipeline runbooks

What to do when the deal pipeline, Supabase, Vercel or the schedule breaks. Moved here on 2026-12-17 from the `devops` and `sre` agents, which carried identical copies.

**Owners:** the `devops` and `sre` agents. DevOps owns the infrastructure fixes; SRE owns the monitoring that detects the problem. For what a healthchecks.io ping does and does not mean, read `docs/runbooks/healthcheck-ping.md` first.

---

## Runbook 1: Pipeline Failed — One Source
**Symptom:** the run is `degraded`: one retailer reported `source-unavailable` / `source-changed` / `below-expected-yield` / `partially-parsed` in the job summary, NDJSON log and `pipeline_runs.store_results`.
**Impact:** the other six retailers are refreshed; the failing store keeps its previous deals (stale sweep skips it) until they expire.
**Diagnosis:**
1. Go to GitHub → Actions → latest pipeline run
2. Click the failed job → read the error log
3. Common causes: a retailer endpoint down (503), flyer/HTML structure changed (parse error), weekly flyer not yet published (404 before Wed/Thu)
**Fix:**
- If source is temporarily down: wait for the next scheduled run (Mon/Tue/Thu); dispatch manually only if the PM approves — a dispatch re-collects all seven retailers (see the comment in `pipeline.yml`)
- If the source changed shape: update that retailer's adapter in `pipeline/collection/infrastructure/<retailer>/` test-first against a newly captured fixture
- If a source changed shape: compare against the saved fixture in the module's test fixtures; a parse yielding 0 items is `SourceChanged`, not success

## Runbook 2: Pipeline Failed — Whole Run
**Symptom:** `process-and-store` failed (exit 1, or exit 75 on both attempts); healthchecks.io e-mail received
**Impact:** No new data this week. Site shows last week's data + "Deals may be outdated" banner.
**Diagnosis:**
1. Read the job log and job summary of the failed run (alerts are annotations)
2. Check if GitHub Actions itself had an outage (githubstatus.com)
3. Check if Supabase is reachable
**Fix:**
- Re-run manually
- If persistent: reproduce locally with `cd pipeline && npm start` (= `tsx run.ts`) or the failing adapter's tests

## Runbook 3: Supabase Paused
**Symptom:** Site loads but shows no data. Supabase queries timeout.
**Impact:** Users see empty page or loading spinner.
**Diagnosis:**
1. Go to supabase.com → your project → check if it says "Paused"
**Fix:**
1. Click "Restore project" in Supabase dashboard
2. Wait 1-2 minutes for it to come back online
3. Verify by checking the site
4. Ensure the keep-alive step is in the pipeline workflow

## Runbook 4: Vercel Deployment Failed
**Symptom:** Site shows old version or build error page.
**Diagnosis:**
1. Go to vercel.com → basketch project → Deployments
2. Check the latest deployment status and build logs
**Fix:**
- Read the build error → usually a TypeScript or import error
- Fix the code, push again

## Runbook 5: Performance Degraded
**Symptom:** Lighthouse score dropped below 90, or users report slow loading.
**Diagnosis:**
1. Run Lighthouse audit on the live URL
2. Check bundle size: did a new dependency add weight?
3. Check Supabase query time: is the query slow?
**Fix:**
- Large bundle: check for unnecessary imports, tree-shake
- Slow query: check indexes, check if too many active deals
- Image loading: check if images are lazy-loaded

## Runbook 6: Schedule Disabled
**Symptom:** no pipeline runs; healthchecks.io reports missing ping.
**Fix:** `gh workflow enable pipeline.yml` (or Actions → Deal Pipeline → Enable workflow); check `gh workflow list --all`.
