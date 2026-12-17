---
title: md-kit
subtitle: Build Markdown reports into PDFs and HTML pages with Pandoc and WeasyPrint
---

# md-kit

Shared build for Markdown content repos: one `make` in the repo root turns every `.md` file into a styled PDF and a self-contained HTML page in `build/`, with an index page per folder to browse them. `make serve` shows the pages in the browser and rebuilds them on change. The kit lives in its own repo and is added to each content repo as a **git subtree** in `kit/`, so a content repo builds on its own after a plain `git clone`.

md-kit carries no branding. Logos, colours and fonts live in the content repo's `theme/` folder. A repo without a theme gets the neutral base style.

# Layout

```
md-kit/                       # this repo
├── kit.mk                    # build rules, included by the content repo's Makefile
├── templates/
│   ├── report.html           # Pandoc HTML template (title page, TOC), for PDF and HTML
│   ├── nav.html              # HTML only: index link and PDF button
│   └── theme-toggle.html     # HTML only: light / dark toggle
├── css/base.css              # neutral base style, colours as CSS variables, dark mode
├── filters/md-to-html-links.lua  # HTML only: links to .md files point to .html
├── scripts/
│   ├── gen-indexes.py        # index.html per folder
│   └── serve.sh              # make serve
└── README.md

content-repo/
├── Makefile                  # a few settings, then: include kit/kit.mk
├── kit/                      # md-kit, as a git subtree (do not edit casually, see below)
├── theme/                    # optional: brand.css, logos, fonts
├── *.md, notes/*.md, ...     # content
└── build/                    # generated, gitignored
```

# Prerequisites

- [Pandoc](https://pandoc.org) 3.x
- [WeasyPrint](https://weasyprint.org) (`pip install weasyprint` or `brew install weasyprint`)
- GNU make and git (macOS: Xcode command line tools)
- Python 3 (index pages and `make serve`)

# Setting up a content repo

## 1. Add the kit

From the root of the content repo, with a clean working tree and at least one commit:

```sh
git subtree add --prefix=kit <md-kit-url> main --squash
```

`<md-kit-url>` is the md-kit remote, for example `git@github.com:<user>/md-kit.git`, or a local path such as `../md-kit` while you work on one machine.

## 2. Create the Makefile

Create `Makefile` in the repo root:

```make
# Build settings for this repo. The rules live in md-kit (kit/), see kit/README.md.
THEME      := theme                # folder with brand.css; leave empty for no branding
EXCLUDE    :=                      # folders not to build, e.g. chats emails
KIT_REMOTE := <md-kit-url>         # used by make kit-pull / kit-push
KIT        ?= kit

include $(KIT)/kit.mk
```

## 3. Ignore the build output

Add to `.gitignore`:

```
build/
.DS_Store
```

## 4. Optional: add a theme

Create `theme/brand.css`. It is loaded after `kit/css/base.css`, so it only needs what differs. Colours and fonts are CSS variables in `base.css` (`--accent`, `--fg`, `--bg`, `--font-body`, ...), so a theme usually sets a few variables and adds a logo. Paths in `url()` are relative to `brand.css`, so the logo goes next to it:

```css
/* theme/brand.css */
:root {
    --accent: #0b7a75;                 /* links, date, rules, blockquote bar */
}

@page {
    @top-right { content: url("logo.svg"); }   /* logo on every PDF page */
}

#title-block-header::before {                  /* logo on the title page */
    content: url("logo.svg");
    display: block;
    margin-bottom: 48px;
}
```

**Dark mode.** The HTML pages have a light / dark toggle; `base.css` switches the variables to dark values. If the theme changes a variable, set it for dark mode too, and make a dark logo readable, in the same two blocks that `base.css` uses:

```css
@media screen {
    @media (prefers-color-scheme: dark) {      /* system setting */
        html:not([data-theme="light"]) { --accent: #0b7a75; }
        html:not([data-theme="light"]) #title-block-header::before { filter: invert(1) hue-rotate(180deg); }
    }
    html[data-theme="dark"] { --accent: #0b7a75; }   /* toggle button */
    html[data-theme="dark"] #title-block-header::before { filter: invert(1) hue-rotate(180deg); }
}
```

`invert(1) hue-rotate(180deg)` turns a black logo white and keeps its colours roughly the same. Alternatively, point `content:` to a separate light logo in these blocks.

**Fonts** belong in the theme too: put the files in `theme/fonts/` and add an `@font-face` rule to `brand.css`.

Without a `theme/` folder (or with `THEME :=` empty), only the base style is used.

## 5. Build and commit

```sh
make            # build every .md into build/
git add Makefile .gitignore theme
git commit -m "Build with md-kit"
```

# Daily use

| Command | What it does |
|---|---|
| `make` / `make all` | Build every changed `.md` into a PDF and an HTML page in `build/`, plus the index pages |
| `make pdf` | PDFs only |
| `make html` | HTML pages and index pages only |
| `make serve` | Build, serve `build/` at <http://127.0.0.1:8000/> and rebuild on change; `PORT=8080` for another port. If the port is taken, the next 20 ports are tried (`PORT_TRIES=...` to change); Ctrl-C stops it |
| `make build/notes/x.pdf` | Build one file |
| `make list` | Show which `.md` files are built |
| `make clean` | Delete `build/` |
| `make -j4` | Build in parallel |

The output mirrors the folders: `notes/x.md` becomes `build/notes/x.pdf` and `build/notes/x.html`.

Every `.md` file is built, except files in `kit/` (and any other copy of md-kit), the theme folder, `build/`, hidden folders and the folders in `EXCLUDE`. Images are looked up next to the `.md` file first, then from the repo root.

# Browsing the HTML

- **Self-contained pages.** Each `.html` file has its CSS, images and logo embedded, so it opens on its own and can be sent as a single file.
- **Links between reports.** A link to another report, `[Funding brief](tp-extension-funding-brief.md)`, points to the `.html` page in the HTML version. External links are not changed.
- **Index pages.** Every folder in `build/` gets an `index.html` that lists its pages (title, subtitle, date) and subfolders. Open `build/index.html` to start. If a folder has its own `index.md`, its content is shown above the list, and the index page gets a PDF as well.
- **Navigation.** Each page links back to its folder's index (index pages link to the parent folder), and has a **PDF** button that opens the PDF of the same page in a new tab.
- **Light / dark.** The button top right switches between light and dark. Without a choice, the system setting is used; the choice is remembered in the browser.
- **`make serve`** listens on 127.0.0.1 only, so the pages are not visible to other machines on the network. It rebuilds by running `make all` every 2 seconds; make only rebuilds what changed, so no file watcher is needed. Reload the page in the browser after a change.

The PDF button works when `build/` is served (`make serve`) or opened from disk, because the PDF sits next to the page. A single `.html` file sent on its own has no PDF next to it.

# Writing a report

Start each file with YAML front matter. All fields are optional; `title` creates the title page.

```yaml
---
title: Report title
subtitle: Optional subtitle
date: 30 November 2026
status: Draft v0.1
summary: 'One or two sentences shown on the title page.'
show-toc: false      # optional: no table of contents
---
```

- The table of contents is generated from `#` to `###` headings. To leave it out, e.g. for short notes, add `show-toc: false` to the front matter.
- **Figures** get a numbered caption below them from the image's alt text: `![End-to-end process](images/process.png)` gives "Figure 1. End-to-end process".
- **Tables** get a numbered caption above them from a `Table:` line before the table:

  ```markdown
  Table: Cost estimate by cost type

  | Cost type | Cost |
  |---|---|
  | Engineering | €60–125k |
  ```

- Column widths follow the length of the dashes in the separator row (`|----|----------------|`) once a row is longer than the page.
- Task lists (`- [ ]`, `- [x]`) render as checkboxes.

# Changing the kit

The kit is shared, so changes flow in two directions: from md-kit into the content repos (`make kit-pull`), and from a content repo back into md-kit (`make kit-push`).

## Which way to work

| Situation | Do |
|---|---|
| Planned kit change (a new feature) | Work in md-kit, test it from a content repo with `make KIT=../md-kit`, commit in md-kit, then `make kit-pull` in each content repo |
| Quick fix while writing a report | Edit `kit/` in the content repo, commit it on its own, `make kit-push`, then `make kit-pull` in the other content repos |

The first way keeps md-kit's history cleanest. The second is fine for small fixes.

## New md-kit version into a content repo: `make kit-pull`

```sh
# the working tree must be clean
make kit-pull      # git subtree pull --prefix=kit $(KIT_REMOTE) main --squash
make               # rebuild with the new kit
```

This adds two commits to the content repo: one squashed commit with md-kit's changes, and a merge commit "Update md-kit". If `kit/` was also changed locally, git merges the two like any other merge; resolve conflicts as usual and commit.

## Content repo changes back into md-kit: `make kit-push`

```sh
# edit kit/..., test with make
git add kit/
git commit -m "Fix caption spacing"    # a commit that touches only kit/
make kit-push                         # git subtree push --prefix=kit $(KIT_REMOTE) main
```

`git subtree push` takes every commit that touched `kit/`, rewrites it as if `kit/` were the root, and pushes the result to md-kit. Afterwards run `make kit-pull` in the other content repos.

Keep kit commits separate from content commits. A mixed commit is pushed too, but its message then talks about content that has nothing to do with md-kit.

## When md-kit is a local folder

While `KIT_REMOTE` points to a local checkout (e.g. `../md-kit`) instead of a server, git refuses to push into the branch that is checked out there. Allow it once in md-kit:

```sh
git -C ../md-kit config receive.denyCurrentBranch updateInstead
```

A push then updates md-kit's files directly, as long as md-kit has no uncommitted changes. With md-kit on a server (GitHub, Azure DevOps) this is not needed.

## Build commit hash: `SHOW_COMMIT`

With `SHOW_COMMIT := yes` in the Makefile, every PDF shows the repo's short commit hash on the title page ("Build: 1106ea2") and in small grey text in the footer. A build with uncommitted changes gets the suffix `-modified` ("Build: 1106ea2-modified"); set `COMMIT_SUFFIX` to change it. Off by default.

## Rules of thumb

- Branding never goes into `kit/`; put it in `theme/`.
- To test a kit change before pulling it, build against the working copy: `make KIT=../md-kit`.
- `kit-push` and `kit-pull` fail with a message if `KIT_REMOTE` is not set in the Makefile.
