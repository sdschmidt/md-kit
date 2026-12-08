# md-kit: build every Markdown file of a content repo into a PDF and a
# self-contained HTML page, plus an index page per folder.
#
# Include this file from the content repo's top-level Makefile:
#
#   THEME      := theme                        # optional, folder with brand.css
#   SHOW_COMMIT := yes                         # optional, build commit hash in the PDF
#   EXCLUDE    := chats emails                 # optional, folders not to build
#   KIT_REMOTE := git@github.com:you/md-kit.git
#   include kit/kit.mk
#
# Targets: all (default: pdf + html), pdf, html, serve, list, clean,
# kit-pull, kit-push. See README.md.

# Folder of this file, whatever the content repo calls it (kit/, .md-kit/ ...)
KIT_DIR := $(patsubst %/,%,$(dir $(lastword $(MAKEFILE_LIST))))

BUILD      ?= build
THEME      ?=
EXCLUDE    ?=
KIT_REMOTE ?=
KIT_BRANCH ?= main
PORT       ?= 8000
PORT_TRIES ?= 20

# Build commit hash on the title page and in the footer (opt-in).
# COMMIT_SUFFIX is added when the build has uncommitted changes.
SHOW_COMMIT   ?=
COMMIT_SUFFIX ?= -modified
COMMIT := $(if $(SHOW_COMMIT),$(shell git describe --always --dirty=$(COMMIT_SUFFIX) --abbrev=7 2>/dev/null))

TEMPLATE   := $(KIT_DIR)/templates/report.html
NAV        := $(KIT_DIR)/templates/nav.html
TOGGLE     := $(KIT_DIR)/templates/theme-toggle.html
LINKS_LUA  := $(KIT_DIR)/filters/md-to-html-links.lua
GEN_INDEX  := $(KIT_DIR)/scripts/gen-indexes.py
BASE_CSS   := $(KIT_DIR)/css/base.css
# The theme is optional: without theme/brand.css the base style is used alone.
BRAND_CSS  := $(wildcard $(if $(THEME),$(THEME)/brand.css))
CSS        := $(BASE_CSS) $(BRAND_CSS)
THEME_FILES := $(if $(THEME),$(wildcard $(THEME)/*))

# Every .md file, except the kit, the theme, the build output and EXCLUDE
# Any copy of the kit is skipped, also kit/ while testing with KIT=../md-kit.
KIT_COPIES := $(patsubst ./%,%,$(patsubst %/kit.mk,%,$(shell find . -name kit.mk -not -path './.*' -not -path './$(BUILD)/*')))
SKIP := $(KIT_DIR) $(KIT_COPIES) $(THEME) $(BUILD) $(EXCLUDE)
MD := $(shell find . -name '*.md' -not -path './.*' \
        $(foreach d,$(SKIP),-not -path './$(d)/*') \
        | sed 's|^\./||' | sort)
PDF  := $(addprefix $(BUILD)/,$(MD:.md=.pdf))
# index.md files become the top of their folder's index page (gen-indexes.py)
HTML := $(addprefix $(BUILD)/,$(patsubst %.md,%.html,$(filter-out index.md %/index.md,$(MD))))
INDEX_STAMP := $(BUILD)/.indexes.stamp

# Table of contents, unless the front matter says "show-toc: false"
toc_flags = $(if $(shell awk 'NR==1 && !/^---/ {exit} NR>1 && /^(---|\.\.\.)/ {exit} /^show-toc:[[:space:]]*false/ {print; exit}' $(1)),,--toc --toc-depth=3 -V toc-title="Table of Contents")

PANDOC_COMMON = $< --template $(TEMPLATE) $(addprefix --css ,$(CSS)) \
  --resource-path=$(dir $<):. $(call toc_flags,$<) \
  $(if $(COMMIT),-V commit=$(COMMIT))

.PHONY: all pdf html serve clean list kit-pull kit-push

all: pdf html

pdf: $(PDF)

html: $(HTML) $(INDEX_STAMP)

# build/notes/x.pdf from notes/x.md. Images are found next to the file first,
# then from the repo root.
$(BUILD)/%.pdf: %.md $(TEMPLATE) $(CSS) $(THEME_FILES)
	@mkdir -p $(dir $@)
	pandoc $(PANDOC_COMMON) -o $@ --pdf-engine=weasyprint

# build/notes/x.html: one self-contained file (CSS, images and logo embedded),
# with links to other .md files pointing to their .html pages.
$(BUILD)/%.html: %.md $(TEMPLATE) $(CSS) $(THEME_FILES) $(NAV) $(TOGGLE) $(LINKS_LUA)
	@mkdir -p $(dir $@)
	pandoc $(PANDOC_COMMON) --embed-resources --standalone \
	  --lua-filter=$(LINKS_LUA) --include-in-header=$(TOGGLE) --include-in-header=$(NAV) -o $@

# One index.html per folder, listing its pages and subfolders
$(INDEX_STAMP): $(MD) $(GEN_INDEX) $(CSS) $(THEME_FILES) $(NAV) $(TOGGLE) $(LINKS_LUA)
	@mkdir -p $(BUILD)
	python3 $(GEN_INDEX) --build $(BUILD) --filter $(LINKS_LUA) --css $(CSS) --head $(TOGGLE) $(NAV) -- $(MD)
	@touch $@

# Browse the HTML at http://127.0.0.1:$(PORT)/, rebuilt on change
serve:
	@sh $(KIT_DIR)/scripts/serve.sh $(BUILD) $(PORT) "$(MAKE)" $(PORT_TRIES)

clean:
	rm -rf $(BUILD)

# Show which files would be built
list:
	@printf '%s\n' $(MD)

# Update the kit from its own repo (git subtree, squashed)
kit-pull:
	@test -n "$(KIT_REMOTE)" || { echo "Set KIT_REMOTE in the Makefile"; exit 1; }
	git subtree pull --prefix=$(KIT_DIR) $(KIT_REMOTE) $(KIT_BRANCH) --squash -m "Update md-kit"

# Send changes made to the kit in this repo back to its own repo
kit-push:
	@test -n "$(KIT_REMOTE)" || { echo "Set KIT_REMOTE in the Makefile"; exit 1; }
	git subtree push --prefix=$(KIT_DIR) $(KIT_REMOTE) $(KIT_BRANCH)
