---
name: sql-stepper
description: Step through BigQuery SQL to debug existing code or review AI-generated queries. Covers two distinct workflows: tracing a missing record through CTEs to find where data disappears, and pre-flight checking AI-written SQL before you trust it. With BigQuery MCP connected, can execute each CTE against real data. Without it, performs static analysis. This skill should be used when debugging a query that ran without errors but returned wrong results, or when reviewing SQL that an AI wrote and you want to verify before using it.
---

# SQL Stepper

## Overview

Two different problems, two different workflows. The approach matters.

**Debug mode** — you know something is wrong. A record that should be in the output isn't. The query ran without errors. You need to trace exactly where the data disappears.

**Review mode** — an AI gave you SQL, it ran, results look plausible. "Looks plausible" and "is correct" are different things. You need to verify the logic before trusting it.

Always establish which mode you're in before doing anything else.

---

## Step 0: Establish mode

Ask the user:

> Which situation are you in?
> 1. **Debug** — existing code is running but returning wrong results (a record is missing, a number is off)
> 2. **Review** — AI-generated SQL that you want checked before using

Also ask for the SQL. If BigQuery MCP is available, the user can optionally provide a table reference and you can run queries directly. If not, you'll work from pasted SQL only.

---

## Mode 1: Debug — finding where data disappears

### What you need before starting

| Input | Notes |
|---|---|
| **The SQL** | Paste the full query |
| **The missing record** | A specific identifier (user ID, session ID, event on a specific date) that should appear in output but doesn't. Without this, the step-through has no anchor. |
| **Date range** | The specific date(s) the record should appear on |

If the user hasn't identified a specific missing record yet, tell them to cross-reference their final output against the source data first. There's no point stepping through code until you know exactly what you're chasing.

### Workflow

**Step 1: Limit the data**

Before running anything, the query should be scoped to just the test record. Identify the key identifier and the specific date, and apply them as a filter in the first CTE. If the table is partitioned by date, make sure the partition filter is there — that's where cost adds up fastest.

If BigQuery MCP is available, apply these filters before executing any CTE.

**Step 2: Map all the CTEs**

List every `WITH` block in the query in order. These are the stages the data passes through. You'll work through them one at a time.

**Step 3: Run the first CTE**

In BigQuery, you can highlight a section of code and run only that section — no need to comment anything out. Highlight from `WITH` to the closing bracket of the first CTE, add a `SELECT *` after it, and run.

If BigQuery MCP is available, execute this directly.

Is the test record present?
- **Yes** → move to the next CTE
- **No** → the problem is here. Examine the WHERE clause, JOIN conditions, and any GROUP BY or HAVING logic

**Step 4: Move through each CTE in sequence**

Each CTE feeds the next, so include everything above it when running. Add a `SELECT *` after each CTE and run from the top of the query down to that point.

Check the test record is still present at each stage. When it disappears, that CTE is the culprit.

**At each stage, look for:**
- WHERE clauses that filter more than expected — especially if they reference a field that might be null for some records
- JOINs that silently drop rows when there's no match on one side (INNER JOIN removes non-matching rows; LEFT JOIN preserves them)
- ROW_NUMBER() or deduplication logic that removes the record as a "duplicate" when it shouldn't
- HAVING clauses on aggregations that exclude low-count records

**Step 5: Diagnose and fix**

Once you've identified which CTE drops the record, explain why — point to the specific clause responsible. Suggest a fix. If the fix is structural (wrong join type, wrong deduplication grain), recommend rewriting that CTE rather than patching around it.

**Note on BigQuery temporary tables**

When a query runs in BigQuery, the job information panel shows a destination temporary table. This can be queried directly for a quick sense check. These tables expire after 24 hours.

---

## Mode 2: Review — checking AI-generated SQL before trusting it

### What you need before starting

| Input | Notes |
|---|---|
| **The SQL** | Paste the full query |
| **What it's supposed to do** | A plain-language description of the intended output — what grain, what metrics, what filters |
| **Schema context** | If available: table names, field names, field types. If BigQuery MCP is available, this can be fetched directly. |

### Pre-flight checks (before running anything)

Read through the code before executing a single line. Check these specifically:

**Field types and structure**
If the source data has nested or repeated fields (common in GA4 exports), AI will often reference the wrong type when extracting values. A field returning null for every row with no error message usually means a type mismatch. Check that the AI is pulling from the right field structure for the schema.

**Field and column names**
Names must match the actual schema exactly, including case where it matters. If unsure what's available, run a quick query against the table to list columns or inspect a sample row before proceeding.

**Date and partition formats**
If tables are date-partitioned or use date-based suffixes, check the format matches the setup. Getting this wrong means the query may run against no data and silently return zero rows.

**Deduplication logic**
Depending on the data source, duplicate rows may exist. If the query is counting records, check whether the AI has included deduplication (ROW_NUMBER(), DISTINCT, or QUALIFY). If not, the query may double-count without any error.

**Comments vs SQL**
AI comments can be optimistic. A comment might say "deduplicate by user" while the SQL partitions by the wrong field. The comment is not the source of truth. The SQL is. Read the SQL, not the comments.

### Step through the CTEs

Same highlight-to-run approach as Mode 1, but now you're not chasing a missing record — you're checking each CTE does what it should.

For each CTE, ask:
- Does this return the fields expected?
- Are any key fields returning null where they shouldn't?
- Is the row count at the right grain? (One row per event? Per session? Per user?)
- Is there anything here that wasn't asked for, or anything missing that was?

If the expected output is session-level but the first CTE returns one row per event, that's a structural mismatch. It will compound through every CTE that follows.

Run it small first — limit to a small date range or a specific record you can verify in the source. Use BigQuery's dry run feature to check bytes processed before committing to a full run.

### Validate the final output

Cross-reference the result against something trustworthy: a source report, a previous query known to be correct, or a number that can be verified independently.

Some variation can be normal due to processing differences or definition changes. An order-of-magnitude difference means something is wrong.

Check:
- Are there nulls in fields that should always have a value?
- Are row counts in a sensible range for the data queried?
- Does the date field fall within the requested range?
- Are there unexpected duplicates? Run a count with and without DISTINCT on the key identifier and compare.

### Common AI mistakes in BigQuery SQL

These appear repeatedly:

| Mistake | What it looks like | Why it's a problem |
|---|---|---|
| Wrong field type or structure | Nested field referenced with wrong value type | Returns null for every row, no error |
| Hardcoded test data | Literal ID or date in WHERE clause from the AI's own example | Filters to one specific record, returns nothing for real data |
| Overly helpful filtering | Extra WHERE conditions added "to be safe" | Excludes valid data that should be included |
| Wrong deduplication grain | Deduplication at user level when session level was needed | Either collapses distinct records or leaves duplicates in |
| Wrong aggregation level | Aggregated at users when sessions was requested | Numbers wrong in a way that's easy to miss without checking each CTE |

### Patch or rewrite?

**Patch** — one or two specific issues (wrong field reference, extra WHERE condition). Fix them and re-validate.

**Rewrite the CTE** — the core logic is wrong (wrong grain, wrong join, wrong deduplication approach). Patching around a structural problem is slower and produces messier code. Rewrite that CTE.

**Go back to the AI** — multiple issues across different CTEs. Return with more specific instructions: state exactly what each CTE should return, the grain it should be at, and which fields it needs to produce. Vague prompts produce vague SQL.

---

## Platform Notes

### With BigQuery MCP

When BigQuery MCP is connected, the step-through process becomes active rather than advisory. For each CTE, generate the scoped SQL and execute it directly. Report the row count, flag any nulls in key fields, and confirm the test record is present (in debug mode) or the grain is correct (in review mode).

Always apply a date filter or record filter before executing to avoid unnecessary costs.

### Without BigQuery MCP

Static analysis only. You can still:
- Map all the CTEs and their logic
- Flag likely problem areas in WHERE clauses, JOINs, and deduplication
- Spot common AI mistakes
- Generate the scoped CTE SQL for the user to run manually in the BigQuery console

For Mode 1 (debug), static analysis has real limits — without running the CTEs, you can point at likely suspects but can't confirm where the record disappears. Tell the user they'll need to run each CTE manually using BigQuery's highlight-to-run feature.

### BigQuery: highlight-to-run

In the BigQuery console, selecting a section of SQL and clicking Run executes only the highlighted portion. This makes CTE-by-CTE stepping practical without restructuring the query or creating separate scripts.
