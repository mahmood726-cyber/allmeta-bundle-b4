# One-command gate:  Rscript --no-environ R/validate.R [--recapture] [--no-oracle]   (run from the archive root)
# Rebuilds the corpus and the netmeta reference (both must be byte-identical to the committed files), scores the original and
# fixed captures (Scope A Python package, Scope B web page), runs the planted defects, re-checks the paper-value trace and the
# localisation counts from the committed result files, and exits non-zero on any discrepancy.
source("R/common.R"); check_versions()
suppressPackageStartupMessages({ library(jsonlite) })
args <- commandArgs(TRUE); status <- 0L
fail <- function(...) { cat("FAIL:", ..., "\n"); status <<- 1L }
cat("archive commit:", if (file.exists("COMMIT")) readLines("COMMIT", warn = FALSE)[1] else
  tryCatch(system2("git", c("rev-parse", "HEAD"), stdout = TRUE), error = function(e) "unknown"), "\n")
rebuild_same <- function(script, target) {
  keep <- readLines(target, warn = FALSE)
  e <- new.env(); sys.source(script, envir = e)
  same <- identical(readLines(target, warn = FALSE), keep)
  cat(sprintf("rebuild %-22s: %s\n", target, if (same) "identical" else "DIFFERS"))
  if (!same) { writeLines(keep, target); fail("rebuild of", target, "differs") }
}
rebuild_same("R/build_corpus.R", "corpus/corpus.json")
if (!"--no-oracle" %in% args) rebuild_same("R/oracle.R", "refs/oracle.json")
source("R/compare.R")
corpus <- fromJSON("corpus/corpus.json", simplifyVector = FALSE)
ref <- fromJSON("refs/oracle.json", simplifyVector = FALSE)
cat(sprintf("corpus: %d networks (%d expected refusals)\n", length(corpus$networks), sum(sapply(corpus$networks, `[[`, "expect") == "refuse")))

## Oracle self-checks (app-independent): Q = within + between; star network has Q_between = 0, df 0
self <- do.call(rbind, lapply(names(ref), function(id) { R <- ref[[id]]; if (isTRUE(R$refused) || is.null(R$Q)) return(NULL)
  data.frame(network = id, check = "Q = Q_within + Q_between", pass = abs(R$Q - R$Q_within - R$Q_between) <= TOL * max(1, R$Q)) }))
self <- rbind(self, data.frame(network = "S01", check = "loop-free: between-designs df = 0", pass = ref$S01$df_between == 0))
dir.create("results", showWarnings = FALSE)
write.csv(self, "results/oracle-selfchecks.csv", row.names = FALSE)
# Known: R07 (Linde2016, SEs rounded to 6 dp, 14 multi-arm studies) gives Q - (Q_within + Q_between) = 5.3e-6 (relative 5e-8)
# inside netmeta; the recorded count in expected/paper_values.json is enforced below instead of requiring all to pass.
cat(sprintf("oracle self-checks: %d/%d (failing: %s)\n", sum(self$pass), nrow(self), paste(self$network[!self$pass], collapse = ", ")))

if ("--recapture" %in% args) for (v in c("original", "fixed")) {
  tA <- tempfile(fileext = ".json"); tB <- tempfile(fileext = ".json")
  Sys.setenv(PYTHONHASHSEED = "0")
  rA <- system2(Sys.getenv("P57_PYTHON", "python"), c("-B", "harness/capture_py.py", file.path("app", v), "corpus/corpus.json", tA), stdout = FALSE)
  rB <- system2("node", c("harness/capture_page.cjs", file.path("app", v, "sheaf_nma.html"), "corpus/corpus.json", tB), stdout = FALSE)
  for (x in list(c(tA, "A", rA), c(tB, "B", rB))) {
    same <- x[3] == "0" && identical(readLines(x[1], warn = FALSE), readLines(file.path("captured", sprintf("%s-scope%s.json", v, x[2])), warn = FALSE))
    cat(sprintf("recapture %-8s scope %s: %s\n", v, x[2], if (same) "identical" else "DIFFERS")); if (!same) fail("recapture", v, x[2])
  }
}
summ <- function(ch) { s <- aggregate(cbind(checks = 1, passed = as.integer(pass)) ~ check, data = ch, FUN = sum); s }
load_cap <- function(v, s) { f <- file.path("captured", sprintf("%s-scope%s.json", v, s)); if (file.exists(f)) fromJSON(f, simplifyVector = FALSE) else NULL }
score <- function(v, amended = TRUE) {
  capA <- load_cap(v, "A"); capB <- load_cap(v, "B")
  if (is.null(capA) || is.null(capB)) { fail("missing capture for", v); return(NULL) }
  ch <- compare(capA, capB, ref, corpus, amended)
  tag <- if (amended) v else paste0(v, "-prereg")
  write.csv(ch, file.path("results", paste0("checks-", tag, ".csv")), row.names = FALSE)
  write.csv(summ(ch), file.path("results", paste0("summary-", tag, ".csv")), row.names = FALSE)
  cat(sprintf("%-17s %d/%d checks passed  [%s]\n", if (amended) paste(v, "(A3)") else paste(v, "(prereg)"), sum(ch$pass), nrow(ch),
              paste(sprintf("%s %d/%d", summ(ch)$check, summ(ch)$passed, summ(ch)$checks), collapse = "; ")))
  ch
}
origP <- score("original", FALSE); fixedP <- score("fixed", FALSE)   # pre-registered scoring (R03 unscorable)
orig <- score("original"); fixed <- score("fixed")                    # with post hoc amendment A3
if (!is.null(fixed) && !all(fixed$pass)) fail("fixed capture not N/N")
if (!is.null(orig) && !is.null(fixed) && nrow(orig) != nrow(fixed)) fail("original and fixed have different check counts")

## Planted defects on the fixed capture: each must add failures
pl <- list()
if (!is.null(fixed)) {
  A <- load_cap("fixed", "A"); B <- load_cap("fixed", "B")
  tgt <- names(A$networks)[sapply(names(A$networks), function(id) isTRUE(A$networks[[id]]$gii$ok) && A$networks[[id]]$gii$value > 0)][1]
  P1 <- A; P1$networks[[tgt]]$gii$value <- P1$networks[[tgt]]$gii$value * (1 + 1e-8)
  P2 <- A; P2$networks[[tgt]] <- NULL
  P3 <- A; rv <- unlist(P3$networks[[tgt]]$residuals$value); j <- which(abs(rv) > 1e-6)[1]
  P3$networks[[tgt]]$residuals$value[[j]] <- -rv[j]
  for (nm in c("P1", "P2", "P3")) {
    ch <- compare(get(nm), B, ref, corpus); rej <- sum(!ch$pass) > sum(!fixed$pass)
    pl[[nm]] <- list(target = tgt, rejected = rej, failing_checks = sum(!ch$pass))
    cat(sprintf("planted %s (%s on %s): %s (%d failing checks)\n", nm, c(P1 = "GII x (1+1e-8)", P2 = "network removed from capture",
        P3 = "one residual sign flipped")[[nm]], tgt, if (rej) "REJECTED" else "NOT REJECTED", sum(!ch$pass)))
    if (!rej) fail("planted", nm, "not rejected")
  }
}
## Paper-value trace and localisation counts (from committed result files)
pv <- fromJSON("expected/paper_values.json", simplifyVector = FALSE)
lookup <- function(path) { parts <- strsplit(path, "#", fixed = TRUE)[[1]]; x <- fromJSON(parts[1], simplifyVector = FALSE)
  for (k in strsplit(parts[2], ".", fixed = TRUE)[[1]]) x <- if (grepl("^[0-9]+$", k)) x[[as.integer(k)]] else x[[k]]; x }
tr <- do.call(rbind, lapply(pv$trace, function(t) { got <- lookup(t$source)
  data.frame(claim = t$claim, paper = as.character(t$paper), reproduced = as.character(got), matches = identical(as.character(t$paper), as.character(got)),
             expected_match = isTRUE(t$expected_match), stringsAsFactors = FALSE) }))
write.csv(tr, "results/paper_trace_check.csv", row.names = FALSE)
cat(sprintf("paper-value trace: %d/%d paper numbers reproduced (recorded: %d/%d)\n", sum(tr$matches), nrow(tr), sum(tr$expected_match), nrow(tr)))
if (any(tr$matches != tr$expected_match)) fail("paper trace differs from the recorded trace")
gc <- list(original_prereg = if (!is.null(origP)) list(passed = sum(origP$pass), total = nrow(origP)),
           fixed_prereg = if (!is.null(fixedP)) list(passed = sum(fixedP$pass), total = nrow(fixedP)),
           original = if (!is.null(orig)) list(passed = sum(orig$pass), total = nrow(orig)),
           fixed = if (!is.null(fixed)) list(passed = sum(fixed$pass), total = nrow(fixed)),
           planted = lapply(pl, function(p) p$rejected), oracle_selfchecks = list(passed = sum(self$pass), total = nrow(self)),
           trace = list(matched = sum(tr$matches), total = nrow(tr)))
for (k in names(pv$gate)) { want <- pv$gate[[k]]; got <- gc[[k]]
  if (!identical(toJSON(want, auto_unbox = TRUE), toJSON(got, auto_unbox = TRUE))) fail("gate count", k, "differs from expected/paper_values.json") }
writeLines(toJSON(gc, auto_unbox = TRUE, pretty = TRUE), "results/gate_counts.json")
cat(if (status == 0L) "GATE PASS\n" else "GATE FAIL\n"); quit(status = status)
