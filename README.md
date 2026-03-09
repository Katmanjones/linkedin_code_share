# LinkedIn Code Share

A collection of SQL queries, scripts, and configuration files shared alongside LinkedIn posts. Each folder corresponds to a topic or tool, with files you can adapt for your own projects.

---

## Contents

### [`information_schema/`](information_schema/)

BigQuery `INFORMATION_SCHEMA` queries for understanding and auditing your data warehouse.

| File | Description |
|------|-------------|
| [`what_table_used_for.sql`](information_schema/what_table_used_for.sql) | Identifies how each table in your project has been used over the last 30 days — including job counts, last used date, downstream tables created from it, and any Looker Studio reports that query it. |

### [`claude_md/`](claude_md/)

`CLAUDE.md` files for use with [Claude Code](https://claude.ai/claude-code). These files configure Claude's behaviour within a project — defining conventions, context, and instructions.

| File | Description |
|------|-------------|
| [`sql-stepper.md`](claude_md/sql-stepper.md) | A Claude Code skill for stepping through BigQuery SQL — debug mode traces a missing record through each CTE, review mode runs pre-flight checks on AI-generated queries. |

---

## Usage

Queries are written for **Google BigQuery**. Where region-specific endpoints are used (e.g. `region-europe`), update these to match your own BigQuery region.

---

## Notes

- Queries use `INFORMATION_SCHEMA.JOBS_BY_PROJECT`, which requires the **BigQuery Job User** role or higher.
- Some queries require access to project-level metadata — ensure you're running them in the correct project context.
