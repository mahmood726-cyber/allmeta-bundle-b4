# One-command gate:  Rscript --no-environ R/validate.R [--recapture]     (run from the archive root)
# Builds the app-independent references (netmeta on dose-split networks, oracle self-checks), scores the captured
# original and corrected pages against O1-O5, runs the planted defects, compares the counts with
# expected/paper_values.json and exits non-zero on any discrepancy.
source("R/common.R")
suppressPackageStartupMessages({ library(jsonlite) })
check_versions()
cat("versions:", versions_string(), "\n")
if (file.exists("COMMIT")) cat("archive copy commit:", readLines("COMMIT", warn = FALSE)[1], "\n")
args <- commandArgs(TRUE)
source("R/compare.R")
corpus <- fromJSON("corpus/corpus.json", simplifyVector = FALSE)
dir.create("results", showWarnings = FALSE); dir.create("refs", showWarnings = FALSE)
status <- 0L

## app-independent references
split_ds <- unique(vapply(Filter(function(r) r$kind == "split", corpus$runs), `[[`, "", "dataset"))
refs_split <- setNames(lapply(split_ds, function(nm) o2_netmeta(ds_df(corpus, nm))), split_ds)
writeLines(toJSON(refs_split, auto_unbox = TRUE, digits = NA, pretty = TRUE), "refs/netmeta_split.json")
self <- oracle_selfchecks(corpus, refs_split)
write.csv(self, "results/oracle-selfchecks.csv", row.names = FALSE)
cat(sprintf("oracle self-checks (app-independent): %d/%d\n", sum(self$pass), nrow(self)))
if (!all(self$pass)) status <- 1L

if ("--recapture" %in% args) {
  for (v in c("original", "fixed")) {
    if (!dir.exists(file.path("app", v))) next
    tmp <- file.path(tempdir(), paste0(v, ".json"))
    rc <- system2("node", c("harness/run_app.cjs", file.path("app", v), "corpus/corpus.json", tmp), stdout = FALSE)
    same <- rc == 0 && identical(readLines(tmp, warn = FALSE), readLines(file.path("captured", paste0(v, ".json")), warn = FALSE))
    cat(sprintf("recapture %-8s: %s\n", v, if (same) "identical" else "DIFFERS")); if (!same) status <- 1L
  }
}

gated <- function(ch) ch[!is.na(ch$tol) | ch$quantity %in% c("Q0", "Q5", "capture"), ]
summ <- function(ch) { g <- gated(ch); aggregate(cbind(checks = 1, passed = as.integer(g$pass)) ~ quantity, data = g, FUN = sum) }
score <- function(variant) {
  f <- file.path("captured", paste0(variant, ".json"))
  if (!file.exists(f)) { cat("MISSING capture:", f, "\n"); return(NULL) }
  ch <- compare(fromJSON(f, simplifyVector = FALSE), corpus, refs_split)
  write.csv(ch, file.path("results", paste0("checks-", variant, ".csv")), row.names = FALSE)
  write.csv(summ(ch), file.path("results", paste0("summary-", variant, ".csv")), row.names = FALSE)
  g <- gated(ch)
  cat(sprintf("%-9s %d/%d gated checks passed (%d non-identified targets listed, not gated)\n", variant, sum(g$pass), nrow(g),
              sum(ch$quantity == "nonidentified target (not gated)")))
  print(summ(ch), row.names = FALSE)
  ch
}
orig <- score("original"); fixed <- score("fixed")
if (is.null(orig)) status <- 1L
if (!is.null(fixed) && !all(gated(fixed)$pass)) status <- 1L
if (is.null(fixed)) cat("no corrected capture yet\n")

## pre-registered O3 (metafor for every design; A6) - reported, not gated
options(p61.prereg.metafor = TRUE); dir.create("results/prereg-O3", showWarnings = FALSE)
for (v in c("original", "fixed")) {
  f <- file.path("captured", paste0(v, ".json")); if (!file.exists(f)) next
  ch <- gated(compare(fromJSON(f, simplifyVector = FALSE), corpus, refs_split)); q3 <- ch[grepl("^Q3", ch$quantity), ]
  write.csv(q3, file.path("results/prereg-O3", paste0("q3-", v, ".csv")), row.names = FALSE)
  cat(sprintf("pre-registered O3 (metafor everywhere), %s: Q3 %d/%d; all gated %d/%d\n", v, sum(q3$pass), nrow(q3), sum(ch$pass), nrow(ch)))
}
options(p61.prereg.metafor = FALSE)

## descriptive (not gated): dose-split networks with the page default multi-arm adjust ON
desc <- function(variant) {
  f <- file.path("captured", paste0(variant, ".json")); if (!file.exists(f)) return(NULL)
  cap <- fromJSON(f, simplifyVector = FALSE)
  do.call(rbind, lapply(Filter(function(r) r$kind == "split" && isTRUE(r$multiArm), corpus$runs), function(r) {
    ref <- refs_split[[r$dataset]]; a <- cap[[r$id]]$nodes
    if (!length(ref$nodes)) return(NULL)
    data.frame(variant = variant, dataset = r$dataset, node = names(ref$nodes),
      netmeta = unlist(ref$nodes), page = vapply(names(ref$nodes), function(n) if (is.null(a[[n]]) || is.character(a[[n]])) NA_real_ else as.numeric(a[[n]]), 0),
      stringsAsFactors = FALSE)
  }))
}
dd <- rbind(desc("original"), desc("fixed"))
if (!is.null(dd)) { dd$abs_diff <- abs(dd$page - dd$netmeta); write.csv(dd, "results/descriptive_multiarm_on.csv", row.names = FALSE) }

## planted defects on the corrected capture (fall back to the original capture if no corrected one exists yet)
plants <- list()
base_variant <- if (!is.null(fixed)) "fixed" else "original"
base_ch <- if (!is.null(fixed)) fixed else orig
if (!is.null(base_ch)) {
  base <- fromJSON(file.path("captured", paste0(base_variant, ".json")), simplifyVector = FALSE)
  bt <- gated(base_ch)
  # P1: the Q1 target with the largest |reference| ; P3: the Q3 REML tau^2 with the largest |reference|
  q1 <- bt[bt$quantity == "Q1 target", ]; q1 <- q1[order(-abs(as.numeric(q1$ref))), ][1, ]
  q3 <- bt[bt$quantity == "Q3 tau2 REML", ]; q3 <- q3[order(-abs(as.numeric(q3$ref))), ][1, ]
  P1 <- base; k <- which(vapply(P1[[q1$run]]$stats, function(s) identical(s$treatment, q1$item), logical(1)))
  P1[[q1$run]]$stats[[k]]$target <- P1[[q1$run]]$stats[[k]]$target * (1 + 1e-8)
  P2 <- base; drop_id <- q1$run; P2[[drop_id]] <- NULL
  P3 <- base; P3[[q3$run]]$tau2ByTreatment[[q3$item]] <- P3[[q3$run]]$tau2ByTreatment[[q3$item]] * (1 + 1e-6)
  for (nm in c("P1", "P2", "P3")) {
    ch <- gated(compare(get(nm), corpus, refs_split))
    key <- function(x) paste(x$run, x$quantity, x$item, sep = '|')
    rej <- length(setdiff(key(ch[!ch$pass, ]), key(bt[!bt$pass, ]))) > 0   # a check fails that did not fail before (A7)
    tgt <- c(P1 = paste(q1$run, q1$item), P2 = drop_id, P3 = paste(q3$run, q3$item))[[nm]]
    plants[[nm]] <- list(rejected = rej, failed_checks = sum(!ch$pass), target = tgt)
    cat(sprintf("planted %s (%s; %s): %s (%d failing gated checks vs %d)\n", nm,
      c(P1 = "Q1 target x (1+1e-8)", P2 = "one configuration dropped", P3 = "Q3 REML tau2 x (1+1e-6)")[[nm]], tgt,
      if (rej) "REJECTED" else "NOT REJECTED", sum(!ch$pass), sum(!bt$pass)))
    if (!rej) status <- 1L
  }
  cat(sprintf("PLANTED DEFECTS (on %s capture): %d/%d rejected\n", base_variant, sum(sapply(plants, `[[`, "rejected")), length(plants)))
}

counts <- list(
  original = if (!is.null(orig)) list(passed = sum(gated(orig)$pass), total = nrow(gated(orig))),
  fixed = if (!is.null(fixed)) list(passed = sum(gated(fixed)$pass), total = nrow(gated(fixed))),
  oracle_selfchecks = list(passed = sum(self$pass), total = nrow(self)),
  planted = lapply(plants, function(p) p$rejected))
writeLines(toJSON(counts, auto_unbox = TRUE, pretty = TRUE), "results/gate_counts.json")
if (file.exists("expected/paper_values.json")) {
  ex <- fromJSON("expected/paper_values.json", simplifyVector = FALSE)$gate
  same <- identical(toJSON(ex, auto_unbox = TRUE), toJSON(counts, auto_unbox = TRUE))
  cat("expected/paper_values.json gate counts:", if (same) "MATCH" else "MISMATCH", "\n")
  if (!same) status <- 1L
}
cat(if (status == 0) "GATE PASS\n" else "GATE FAIL\n")
quit(status = status)
