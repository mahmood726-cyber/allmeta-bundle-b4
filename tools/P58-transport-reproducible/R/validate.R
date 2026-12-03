# One-command gate:  Rscript --no-environ R/validate.R [--no-oracle] [--recapture]     (run from the archive root)
# Rebuilds the R reference, scores the captured original and corrected sources (as pre-registered and with the post-hoc
# amendment A8), runs the planted defects, compares the counts with expected/paper_values.json and exits non-zero on any
# discrepancy.
source("R/common.R")
check_versions()
args <- commandArgs(TRUE)
if (file.exists("COMMIT")) cat("archive copy commit:", readLines("COMMIT", warn = FALSE)[1], "\n")
if (!"--no-oracle" %in% args) { rc <- system2(file.path(R.home("bin"), "Rscript"), c("--no-environ", "R/oracle.R")); if (rc != 0) { cat("oracle FAILED\n"); quit(status = 1) } }
source("R/compare.R")
corpus <- read_json1("corpus/corpus.json")
ref <- read_json1("refs/oracle.json")
dir.create("results", showWarnings = FALSE)
status <- 0L

if ("--recapture" %in% args) {           # re-run every capture and require byte-identical output
  for (v in c("original", "fixed")) {
    tmp <- file.path(tempdir(), paste0("pages-", v, ".json"))
    rc <- system2("node", c("harness/run_app.cjs", file.path("app", v), "corpus/corpus.json", tmp), stdout = FALSE)
    same <- rc == 0 && identical(readLines(tmp, warn = FALSE), readLines(file.path("captured", paste0("pages-", v, ".json")), warn = FALSE))
    cat(sprintf("recapture pages %-8s: %s\n", v, if (same) "identical" else "DIFFERS")); if (!same) status <- 1L
    keep <- file.path("captured", paste0("mte-", v, ".json")); bak <- file.path(tempdir(), paste0("mte-", v, ".json.bak")); file.copy(keep, bak, overwrite = TRUE)
    rc <- system2(file.path(R.home("bin"), "Rscript"), c("--no-environ", "R/run_mte.R", v), stdout = FALSE)
    same <- rc == 0 && identical(readLines(keep, warn = FALSE), readLines(bak, warn = FALSE))
    file.copy(bak, keep, overwrite = TRUE)
    cat(sprintf("recapture MTE   %-8s: %s\n", v, if (same) "identical" else "DIFFERS")); if (!same) status <- 1L
  }
}

score <- function(variant, tag = "") {
  fp <- file.path("captured", paste0("pages-", variant, ".json")); fm <- file.path("captured", paste0("mte-", variant, ".json"))
  if (!file.exists(fp) || !file.exists(fm)) { cat("MISSING capture for", variant, "\n"); status <<- 1L; return(NULL) }
  ch <- rbind(compare_pages(read_json1(fp), ref, corpus), compare_mte(read_json1(fm), ref, corpus))
  write.csv(ch, file.path("results", paste0("checks-", variant, tag, ".csv")), row.names = FALSE)
  s <- aggregate(cbind(checks = 1, passed = as.integer(pass)) ~ tier, data = ch, FUN = sum)
  write.csv(s, file.path("results", paste0("summary-", variant, tag, ".csv")), row.names = FALSE)
  lab <- paste0(variant, tag)
  for (i in seq_len(nrow(s))) cat(sprintf("%-16s %-7s %d/%d checks passed\n", lab, s$tier[i], s$passed[i], s$checks[i]))
  cat(sprintf("%-16s ALL     %d/%d checks passed\n", lab, sum(ch$pass), nrow(ch)))
  ch
}
self <- do.call(rbind, lapply(ref$selfchecks, function(s) data.frame(check = s$check, config = s$config, value = as.numeric(s$value), ref = as.numeric(s$ref), pass = isTRUE(s$pass))))
write.csv(self, "results/oracle-selfchecks.csv", row.names = FALSE)
cat(sprintf("oracle self-checks (app-independent): %d/%d\n", sum(self$pass), nrow(self)))
if (!all(self$pass)) status <- 1L

## As pre-registered (A1-A7 change no app check), then with the post-hoc amendment A8
.ck$amended <- FALSE
orig_pre <- score("original", "-prereg"); fixed_pre <- score("fixed", "-prereg")
.ck$amended <- TRUE
orig <- score("original"); fixed <- score("fixed")
if (is.null(fixed) || !all(fixed$pass)) status <- 1L

## Planted defects: each must add failing checks to the corrected capture
plants <- list()
if (!is.null(fixed)) {
  pg <- read_json1("captured/pages-fixed.json"); mt <- read_json1("captured/mte-fixed.json")
  atid <- names(pg$at)[sapply(pg$at, function(x) !isTRUE(x$refused))][1]
  tnid <- names(pg$tn)[sapply(names(pg$tn), function(i) !isTRUE(pg$tn[[i]]$refused) && !is.null(pg$tn[[i]]$result$transport$weights) && isTRUE(pg$tn[[i]]$result$transport$converged))][1]
  mtid <- names(mt)[sapply(mt, function(x) is.list(x) && !isTRUE(x$refused) && length(x$target_estimates) > 0)][1]
  base_fail <- sum(!fixed$pass)
  run_plant <- function(nm, label, pgx, mtx, target, required) {
    ch <- rbind(compare_pages(pgx, ref, corpus), compare_mte(mtx, ref, corpus)); rej <- sum(!ch$pass) > base_fail
    cat(sprintf("planted %-3s (%s, %s): %s (%d failing checks)%s\n", nm, label, target, if (rej) "REJECTED" else "NOT REJECTED", sum(!ch$pass),
                if (required) "" else " [reported, not required: see PREREG A8]"))
    if (required && !rej) status <<- 1L
    list(rejected = rej, failing_checks = sum(!ch$pass), target = target, required = required)
  }
  P <- pg; P$at[[atid]]$result$transported$est <- P$at[[atid]]$result$transported$est * (1 + 1e-8)
  plants$P1 <- run_plant("P1", "AT transported.est x (1+1e-8)", P, mt, atid, TRUE)
  P <- pg; P$tn[[tnid]] <- NULL
  plants$P2 <- run_plant("P2", "TN configuration dropped", P, mt, tnid, TRUE)
  M <- mt; M[[mtid]]$target_estimates[[1]]$lci <- M[[mtid]]$target_estimates[[1]]$lci * (1 + 1e-8)
  plants$P3 <- run_plant("P3", "MTE first target lci x (1+1e-8)", pg, M, mtid, TRUE)
  P <- pg; P$tn[[tnid]]$result$transport$weights[[1]] <- P$tn[[tnid]]$result$transport$weights[[1]] * (1 + 1e-8)
  plants$P4 <- run_plant("P4", "TN first weight x (1+1e-8)", P, mt, tnid, FALSE)
  ok_tn <- names(pg$tn)[sapply(pg$tn, function(x) !isTRUE(x$refused) && isTRUE(x$result$transport$converged))]
  mx <- sapply(ok_tn, function(i) max(unlist(pg$tn[[i]]$result$transport$weights)))
  tnid2 <- ok_tn[which.max(mx)]
  P <- pg; im <- which.max(unlist(P$tn[[tnid2]]$result$transport$weights))
  P$tn[[tnid2]]$result$transport$weights[[im]] <- P$tn[[tnid2]]$result$transport$weights[[im]] * (1 + 1e-8)
  plants$P4b <- run_plant("P4b", sprintf("TN largest weight of all configurations (%.3f) x (1+1e-8), A8", max(mx)), P, mt, tnid2, TRUE)
  req <- Filter(function(p) p$required, plants)
  cat(sprintf("PLANTED DEFECTS: %d/%d rejected (pre-registered P1-P4: %d/4); required for the gate (P1, P2, P3, P4b): %d/%d\n",
              sum(sapply(plants, `[[`, "rejected")), length(plants), sum(sapply(plants[c("P1", "P2", "P3", "P4")], `[[`, "rejected")),
              sum(sapply(req, `[[`, "rejected")), length(req)))
}
tiers <- function(ch) { s <- split(ch$pass, ch$tier); c(lapply(s, function(p) list(passed = sum(p), total = length(p))), list(ALL = list(passed = sum(ch$pass), total = nrow(ch)))) }
counts <- list(prereg = list(original = if (!is.null(orig_pre)) tiers(orig_pre), fixed = if (!is.null(fixed_pre)) tiers(fixed_pre)),
               amended_A8 = list(original = if (!is.null(orig)) tiers(orig), fixed = if (!is.null(fixed)) tiers(fixed)),
               oracle_selfchecks = list(passed = sum(self$pass), total = nrow(self)),
               planted = lapply(plants, function(p) p$rejected))
writeLines(toJSON(counts, auto_unbox = TRUE, pretty = TRUE), "results/gate_counts.json")
if (file.exists("expected/paper_values.json")) {
  ex <- fromJSON("expected/paper_values.json", simplifyVector = FALSE)$gate
  same <- identical(toJSON(ex, auto_unbox = TRUE), toJSON(counts, auto_unbox = TRUE))
  cat("expected/paper_values.json gate counts:", if (same) "MATCH" else "MISMATCH", "\n")
  if (!same) status <- 1L
}
cat("Tier B (Bayesian, Stan): NOT RUN - no C++ toolchain on the validation machine; not counted as a pass\n")
cat(if (status == 0) "GATE PASS\n" else "GATE FAIL\n")
quit(status = status)
