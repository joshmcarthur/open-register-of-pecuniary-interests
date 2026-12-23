---
name: update-register
description: Find newly published registers of pecuniary interests (Parliament or a council), extract them, check them against the source, and import them into ORPI after approval. Use when asked to update, refresh, check or backfill the register, or to add a council.
---

# Update the register

Brings one register at a time into the Open Register of Pecuniary Interests (ORPI): find, extract, check, plan, get approval, import.

These are statements about real, named people. Two rules follow from that:

- **Copy, never reword.** Interests are stored as declared. Don't fix spelling, expand names, merge items or fill gaps.
- **Import only what the person has approved.** They approve a specific plan. If the file or decisions change afterwards, show them the new plan.

Run everything from the repo root. Files you make go in `tmp/`, which git ignores.

## 1. See what's already there

```bash
bin/rails runner 'Source.order(:year, :name).each { |s| puts [ s.year, s.name, s.interests.count, s.metadata&.dig("url") ].join(" | ") }'
```

Say which database this is: development, or a copy of production. Never point this at production without being asked to.

## 2. Find what's new

**Parliament**

- Current register: https://www.parliament.nz/en/mps-and-electorates/members-financial-interests/
- Older registers, amendments, and returns from new MPs: https://www.parliament.nz/en/mps-and-electorates/members-financial-interests/mps-financial-interests/

The annual register usually comes out in May, with interests as at 31 January. New MPs' initial returns are published separately, so look for those after an election or by-election.

**Councils**

The Local Government Act 2002 (section 54A onwards) makes each council keep a register and publish a summary. Search for `<council> register of pecuniary interests elected members`, and use the council's own site. The councils we track are in `db/seeds/jurisdictions.yml`.

Report what you found that isn't in the database, with links and dates, and ask which to import if there is more than one. If a site blocks you, say so and ask for the file. Don't look for a copy elsewhere.

**Amendments** change individual entries in a register that's already published. Don't import one as if it were a full register: every other person would be listed as missing. Show the person the changes and agree how to handle them.

## 3. Extract

Download the PDF to `tmp/<year>-<slug>.pdf`. Then:

```bash
KEEP=true bin/rails "import:serialize[tmp/<year>-<slug>.pdf,tmp/<year>-<slug>.jsonl]"
```

This calls a paid model once per person, about 120 calls for Parliament. Say so before starting. If some people fail, run the same command again: only the failures are retried.

If there are no API keys, or the council publishes a web page rather than a PDF, write the JSONL yourself, one person per line:

```json
{"name":"Jane Smith","party":"","electorate":"Eastern Ward","sections":[{"key":"real_property","items":["Family home, Karori"]}],"source_page_numbers":[4]}
```

Section keys are in `db/seeds/interest_categories.yml`. Use `trusts`, not `beneficial_interests_in_and_trusteeships_of_trusts`, which is a duplicate. Never map by the printed section number: councils number their sections differently.

## 4. Check against the source

```bash
bin/rails "import:check[tmp/<year>-<slug>.jsonl,tmp/<year>-<slug>.pdf]"
```

Look at the PDF for every finding, and fix the JSONL where it's wrong:

- **Headings with no entry:** a person was skipped. Add them.
- **Names not found:** usually a wrong or tidied name.
- **Wording not found:** the model may have reworded or invented it. It can also be a false alarm, where an item runs across a page break or a column.

Then read three entries in full against the PDF, including the longest one. The check can't tell that an item is under the wrong person or category.

A scanned PDF has no text to check against. Compare every entry by eye, and tell the person the automatic check didn't run.

## 5. Plan

```bash
export JSONL_FILE=tmp/<year>-<slug>.jsonl SOURCE_YEAR=<year> JURISDICTION=<slug> ROLE=<member or councillor>
export SOURCE_NAME="<year> Register of Pecuniary and Other Specified Interests"
export SOURCE_URL=<link to the PDF or page>
REPORT=tmp/<year>-<slug>-plan.md bin/rails import:plan
```

For a council, put its name in `SOURCE_NAME`, as source names are unique. If the register is already in the database, reuse its exact name.

The plan changes nothing. Work through its problems:

- **"could be #12 Jane Smith (Wellington City Council)":** the name is already used elsewhere. Look for evidence that it's the same person, such as a news story about a councillor becoming an MP. Tell the person what you found and **let them decide**. Never link two people on the name alone: it would publish one person's interests as another's. Record answers in `tmp/decisions.json` as `{ "Jane Smith": 12 }` or `{ "Jane Smith": "new" }`, and set `DECISIONS=tmp/decisions.json`.
- **Unknown category:** fix the section key in the JSONL.
- **Same person twice:** the extraction split an entry over two pages. Join them.

Things that look wrong even without a problem: far more or fewer people than last time, someone with no interests, a new person whose name nearly matches a missing one, or nearly every interest changed.

## 6. Ask for approval

Give the person:

- the summary counts
- new people, missing people and changed details
- anything the check found that you judged a false alarm, and why
- the path to the full plan

Then ask whether to import it, naming the register and the database. Stop there until they answer.

"Gone" means only that an interest isn't in this register. It might have been reworded or no longer need declaring. Don't describe it as hidden or removed.

## 7. Import and confirm

```bash
bin/rails import:json
bin/rails import:plan
```

The second plan should list 0 interests to create. Open one new person and one changed person in the app and check them against the PDF. For new people, offer `bin/rails "political_entities:fetch_images[<slug>]"`, and check each photo is the right person, as it searches by name.

Finish with what was imported, anything skipped, and what you couldn't check.
