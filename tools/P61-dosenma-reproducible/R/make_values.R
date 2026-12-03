# Writes expected/paper_values.json: every headline number with the file it comes from.
# Rscript --no-environ R/make_values.R   (after R/validate.R)
suppressPackageStartupMessages(library(jsonlite))
g <- fromJSON("results/gate_counts.json", simplifyVector = FALSE)
s_of <- function(f) { x <- read.csv(f, stringsAsFactors = FALSE); setNames(lapply(seq_len(nrow(x)), function(i) list(passed = x$passed[i], checks = x$checks[i])), x$quantity) }
t79 <- function(v) { f <- sprintf("results/tests/test79-%s.json", v); if (!file.exists(f)) return(NULL)
  x <- fromJSON(f, simplifyVector = FALSE); list(passed = x$passed, total = x$total, r_comparisons = x$r_comparisons, by_kind = x$by_kind, source = f) }
nt <- function(v) { f <- sprintf("results/tests/node_test-%s.txt", v); if (!file.exists(f)) return(NULL)
  l <- readLines(f, warn = FALSE); list(passed = as.integer(sub(".*PASSED: *", "", grep("PASSED:", l, value = TRUE)[1])),
    failed = as.integer(sub(".*FAILED: *", "", grep("FAILED:", l, value = TRUE)[1])), source = f) }
pre <- if (file.exists("results/pre-A4/summary-original.csv")) { x <- read.csv("results/pre-A4/summary-original.csv"); list(passed = sum(x$passed), checks = sum(x$checks), source = "results/pre-A4/summary-original.csv") }
desc <- if (file.exists("results/descriptive_multiarm_on.csv")) { d <- read.csv("results/descriptive_multiarm_on.csv")
  lapply(split(d, d$variant), function(z) list(nodes = nrow(z), max_abs_diff = max(z$abs_diff, na.rm = TRUE), missing = sum(is.na(z$page)))) }
out <- list(
  gate = g,
  gate_source = "results/gate_counts.json",
  per_quantity = list(original = s_of("results/summary-original.csv"), fixed = s_of("results/summary-fixed.csv"),
                      source = c("results/summary-original.csv", "results/summary-fixed.csv")),
  pre_A4_original = pre,
  descriptive_multiarm_on = desc, descriptive_source = "results/descriptive_multiarm_on.csv",
  claim_79 = list(original = t79("original"), fixed = t79("fixed")),
  node_test_js = list(original = nt("original"), fixed = nt("fixed")),
  corpus = list(datasets = 18L, runs = 1334L, source = "corpus/corpus.json"))
# worked example: osteopain dose-split network, page against netmeta
cap <- fromJSON("captured/fixed.json", simplifyVector = FALSE)[["osteopain__split|log_linear|fb0|fe|ma0"]]
ref <- fromJSON("refs/netmeta_split.json", simplifyVector = FALSE)[["osteopain__split"]]
we <- data.frame(node = names(ref$nodes), netmeta_vs_placebo = unlist(ref$nodes),
  page_vs_placebo = vapply(names(ref$nodes), function(n) as.numeric(cap$nodes[[n]]), 0), row.names = NULL)
we$abs_diff <- abs(we$page_vs_placebo - we$netmeta_vs_placebo)
write.csv(we, "results/worked_example_osteopain.csv", row.names = FALSE)
out$worked_example <- list(data = "osteopain (MBNMAdose 0.5.1)", licence = "LICENCES.md", nodes = nrow(we), studies = ref$n_studies,
  max_abs_diff = max(we$abs_diff), source = "results/worked_example_osteopain.csv")
dir.create("expected", showWarnings = FALSE)
writeLines(toJSON(out, auto_unbox = TRUE, pretty = TRUE, digits = NA), "expected/paper_values.json")
cat("expected/paper_values.json written\n")
