---
name: update-register
description: Find a council's or Parliament's latest register of pecuniary interests, read it whatever its layout, and prepare it as a draft in ORPI for a person to review and publish. Use when asked to update, check, add or backfill a register.
---

# Update a register

You prepare drafts through the `orpi` MCP server. A person reviews and publishes them. If the `orpi` tools aren't available, say so and point to "Keeping registers up to date" in the README.

These are statements about real, named people, so three rules matter more than speed:

- **Copy the wording.** Don't fix spelling, expand names, shorten or summarise.
- **Every interest needs its source,** and the page or sheet where there is one. If you can't point to it, leave it out and say so.
- **Never guess who someone is.** The reviewer decides that.

## 1. Find the document

Call `list_jurisdictions`. It shows what we already have, where it was found last time and any notes on the layout.

Start from the saved address. Otherwise search for `<council> register of pecuniary interests elected members`, and only use the council's own site.

Check that you have the right one:

- **The statutory register**, not something similar. Some councils also publish a separate list of conflicts or personal interests. The right one usually mentions the Local Government Act 2002, section 54A, or "summary of pecuniary interests".
- **The newest version.** Many councils update theirs during the year. Look for "updated" or "as at" dates in the document, not only on the web page.
- **All of it.** Some publish one page or file per person, or put community boards in a separate file.

For Parliament: https://www.parliament.nz/en/mps-and-electorates/members-financial-interests/

If what we have is already current, say so and stop.

## 2. Choose how to read it

Look at the source before you decide. Councils use all of these, and some change from year to year, so treat the saved notes as a starting point.

| What the council has | What to do |
|---|---|
| A web page with the register on it | Add the page itself. Read it with `read_pages` |
| A web page where the text only appears after it loads, or that blocks downloads | Open it in a browser, expand every section, save it as a PDF or HTML file, and upload that |
| A PDF with text | Add it. Read it with `read_pages` |
| A PDF whose table comes out jumbled | Add it. Use `view_page` to see which column each item is in, and copy the wording from `read_pages` |
| A scan, or handwriting | Add it. Read each page with `view_page` |
| One page or file per person | Add each one, labelled with the person's name |
| An Excel, CSV or Word file | Add it. Read it with `read_pages`. Hidden sheets are marked: don't use them, and tell the reviewer |
| A Google Sheet | Add its export address, ending `/export?format=xlsx`. If that's refused, download it and upload it |
| A search tool, or an old `.xls` or `.doc` file | Get the file for each person from the search. Save old files as `.xlsx`, `.docx` or PDF, then upload |

If a site asks you to prove you are human, or refuses you in a browser too, stop and ask the person for the file.

If there are several versions of the same register, use the one the council treats as the register. If they're equal, prefer the one with real text over a scan.

If your first choice reads badly, or `check_draft` finds a lot of `missing` or `scattered` wording, try another way instead of patching items one at a time.

## 3. Start the draft and read

`create_draft`, then `add_document` for each source. `as_at` is the date the information is current to: the end of the period, or the date of an update. A web page often gives a date for each person: use the latest one, and mention it if they differ.

ORPI keeps a copy of each source, because councils replace their pages. Upload files to `upload_url`, always giving the `url` they came from. Don't look for a copy on another site.

Go through the whole document before saving anything, so that you understand its layout first.

**Work out what the headings or numbers mean.** Councils number their sections differently, so a "6" in one register isn't a "6" in another. The key is usually on the first pages. What councillors declare is set by sections 54E and 54F of the Act, and `list_jurisdictions` shows which clause goes with each category. Go by the meaning of a heading, not its number.

Things that go wrong:

- **Wide tables.** Text from neighbouring columns can run together. Read down each column.
- **People who weren't elected.** Some registers also cover executives and appointed members. Leave them out unless they're community board members or someone asked for them, and tell the reviewer.
- **A partner's interests.** Some councils list these separately. Leave them out unless the register gives them as the member's own, and tell the reviewer.
- **Entries that cross a page.** Give each interest its own page with `{ "text": ..., "pages": [...] }`.
- **Combined headings,** such as "Directorships and employment". Choose by what each item says. If that isn't clear, use the first category in the heading and tell the reviewer.
- **Several interests in one cell.** Bullets, semicolons or line breaks usually mean separate interests. A description after a dash belongs with its interest.
- **"N/A" and "Nil"** aren't interests. Still include the person, with no sections.

Page numbers are the PDF's own, starting at 1, not the ones printed on the page. For a spreadsheet, give the sheet's number instead. Web pages, Word and CSV files don't need one.

## 4. Save and check

`save_entries` in batches of 10 to 20, then `check_draft`.

- **`fix_these`:** fix them all.
- **`missing`:** a word isn't there. Usually the page is wrong or the wording changed. Look again and correct it.
- **`scattered`:** the words are there but not together. Common in tables. Check that you haven't joined two interests.
- **`unreadable`:** a scan. Compare each one with the image yourself, and tell the reviewer it couldn't be checked automatically.

Then check what the server can't: compare the number of people with the document, and read three people in full against the source, including the longest entry. Make sure each interest is under the right person and category.

Look twice if many people are missing compared with last time, or almost everything changed. After an election, that's normal.

## 5. Hand over

`save_notes` with the address, how you read it, and anything unusual about the layout. Notes are about documents, never about people.

Then give the person:

- the review link
- how many people and interests there are, and what changed
- anything you were unsure of, with names and pages
- names that need their decision, with any evidence you found. Don't recommend linking on the name alone.

A missing interest might have been reworded, or might no longer need declaring. Don't describe it as hidden or removed.
