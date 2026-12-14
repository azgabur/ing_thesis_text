# Builds thesis.pdf inside the official TeX Live container image, so no local
# TeX installation is needed. Intermediate files are kept in $(BUILD_DIR).
#
# `make diff REF=<commit>` builds thesis-diff-<commit>.pdf, in which latexdiff
# marks the changes of the working tree against the given commit, branch or tag.

IMAGE     ?= docker.io/texlive/texlive:latest
ENGINE    ?= $(shell command -v podman >/dev/null 2>&1 && echo podman || echo docker)
BUILD_DIR ?= build
LATEXDIFF_FLAGS ?=

# Rootless podman maps the container's root user to the invoking user, so the
# generated files are owned by the user. Docker needs the user set explicitly.
ifeq ($(notdir $(ENGINE)),docker)
USER_ARGS := --user $(shell id -u):$(shell id -g) -e HOME=/tmp
endif

SOURCES := thesis.tex thesis-terms-abbrs.tex thesis.bib latexmkrc fithesis4.cls \
           $(shell find fithesis -type f) $(wildcard markdown.*) $(wildcard figures/*)

# Runs a command of the TeX Live image in the current directory.
TEXLIVE = $(ENGINE) run --rm $(USER_ARGS) -v "$(CURDIR)":/thesis:z -w /thesis $(IMAGE)
LATEXMK = $(TEXLIVE) latexmk -pdf -interaction=nonstopmode -halt-on-error

.PHONY: all clean diff

all: thesis.pdf

thesis.pdf: $(SOURCES)
	$(LATEXMK) -outdir=$(BUILD_DIR) thesis.tex
	cp $(BUILD_DIR)/thesis.pdf $@

# REF is resolved to a commit only when the diff is requested, so that the
# other targets do not need it.
ifneq ($(filter diff,$(MAKECMDGOALS)),)
ifeq ($(REF),)
$(error Set REF to a commit, branch or tag, e.g. make diff REF=HEAD~1)
endif
REF_COMMIT := $(shell git rev-parse --short --verify --quiet '$(REF)^{commit}')
ifeq ($(REF_COMMIT),)
$(error REF=$(REF) does not name a commit)
endif
endif

diff: thesis-diff-$(REF_COMMIT).pdf

# Only thesis.tex is compared. The diff is typeset in the current directory, so
# it uses the current figures, bibliography and abbreviations.
thesis-diff-%.pdf: $(SOURCES)
	mkdir -p $(BUILD_DIR)/diff-$*
	git show $*:thesis.tex > $(BUILD_DIR)/diff-$*/old.tex
	$(TEXLIVE) latexdiff $(LATEXDIFF_FLAGS) $(BUILD_DIR)/diff-$*/old.tex thesis.tex \
		> $(BUILD_DIR)/diff-$*/thesis-diff.tex
	$(LATEXMK) -outdir=$(BUILD_DIR)/diff-$* $(BUILD_DIR)/diff-$*/thesis-diff.tex
	cp $(BUILD_DIR)/diff-$*/thesis-diff.pdf $@

clean:
	rm -rf $(BUILD_DIR) thesis.pdf thesis-diff-*.pdf
