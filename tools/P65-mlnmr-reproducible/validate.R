# One-command gate:  Rscript validate.R     (run from the archive root; needs env P65_RLIB; P65_STAN=1 re-runs multinma)
# Rebuilds the corpus and references, runs both engines as snapshotted (original, and fixed when present), scores them,
# runs the planted defects, compares counts with expected/paper_values.json, exits non-zero on any discrepancy.
source("R/common.R"); source("R/compare.R")
suppressPackageStartupMessages(library(jsonlite))
if (file.exists("COMMIT")) cat("Fresh copy of archive commit:", readLines("COMMIT", warn = FALSE), "\n")
check_versions()
rs <- file.path(R.home("bin"), "Rscript"); py <- "python"
run <- function(cmd, args) { st <- system2(cmd, args); if (st != 0) stop("failed: ", cmd, " ", paste(args, collapse = " ")) }
dir.create("corpus", showWarnings = FALSE); dir.create("results", showWarnings = FALSE)
run(rs, "R/build_corpus.R"); run(rs, "R/oracle.R")
if (Sys.getenv("P65_STAN") == "1" || !file.exists("results/multinma.csv")) run(rs, "R/oracle_multinma.R")
corpus_md5 <- unname(tools::md5sum("corpus/networks.json"))
oracle <- read.csv("results/oracle.csv", stringsAsFactors = FALSE, colClasses = c(oracle = "numeric", tol = "numeric"))
mn <- read.csv("results/multinma.csv", stringsAsFactors = FALSE)
usable <- all(mn$Rhat <= 1.01) && all(mn$Bulk_ESS >= 400) && all(mn$Tail_ESS >= 400) && all(mn$divergences == 0)
cat(sprintf("multinma: max Rhat %.4f, min bulk ESS %.0f, min tail ESS %.0f, divergences %d -> %s\n", max(mn$Rhat), min(mn$Bulk_ESS), min(mn$Tail_ESS), sum(mn$divergences), if (usable) "usable" else "NOT USABLE"))
k6 <- t6_keys(mn)
cols <- c("tier", "engine", "net", "case", "quantity", "label", "oracle", "tol", "value", "dev", "pass", "status")
gate <- function(tag, plant = "", file = NULL) {
  f <- if (is.null(file)) sprintf("results/engine-%s.csv", tag) else file
  if (is.null(file)) { args <- c("-P", "harness/run_engines.py", file.path("app", sub("-.*", "", tag)), f); if (nzchar(plant)) args <- c(args, plant); run(py, args) }
  e <- read.csv(f, stringsAsFactors = FALSE, colClasses = "character")
  s <- score(oracle, e); s6 <- t6_score(k6, s)
  list(all = rbind(s[, cols], s6[, cols]), eng = e)
}
report <- function(g, tag) {
  write.csv(g$all, sprintf("results/checks-%s.csv", tag), row.names = FALSE, na = "")
  t <- tally(g$all); write.csv(t, sprintf("results/summary-%s.csv", tag), row.names = FALSE)
  cat(sprintf("\n== %s ==\n", tag)); print(t, row.names = FALSE)
  cat(sprintf("TOTAL %d/%d%s\n", sum(g$all$pass), nrow(g$all), if (all(g$all$pass)) " (N/N)" else " (NOT N/N)"))
  c(pass = sum(g$all$pass), n = nrow(g$all))
}
counts <- list(); o <- gate("original"); counts$original <- report(o, "original")
base <- o; base_tag <- "original"
if (dir.exists("app/fixed")) { f <- gate("fixed"); counts$fixed <- report(f, "fixed"); base <- f; base_tag <- "fixed" }
# Pre-registered references (frozen in results/prereg before any amendment), scored against both engine versions
po <- read.csv("results/prereg/oracle.csv", stringsAsFactors = FALSE, colClasses = c(oracle = "numeric", tol = "numeric"))
pk <- t6_keys(read.csv("results/prereg/multinma.csv", stringsAsFactors = FALSE))
prereg_score <- function(e, tag) {
  s <- score(po, e); a <- rbind(s[, cols], t6_score(pk, s)[, cols])
  write.csv(a, sprintf("results/checks-prereg-%s.csv", tag), row.names = FALSE, na = "")
  t <- tally(a); write.csv(t, sprintf("results/summary-prereg-%s.csv", tag), row.names = FALSE)
  cat(sprintf("\n== pre-registered references, %s engines ==\n", tag)); print(t, row.names = FALSE)
  cat(sprintf("TOTAL %d/%d%s\n", sum(a$pass), nrow(a), if (all(a$pass)) " (N/N)" else " (NOT N/N)"))
  c(pass = sum(a$pass), n = nrow(a))
}
counts$prereg_original <- prereg_score(o$eng, "original")
if (dir.exists("app/fixed")) { counts$prereg_fixed <- prereg_score(f$eng, "fixed"); run(rs, "R/make_tables.R") }
run(py, c("-P", "harness/capability.py", file.path("app", base_tag), "results/capability.csv"))

# Descriptive: ratio of E4 REML SE (with its Kenward-Roger style term) to the netmeta REML SE
d2 <- base$eng[base$eng$tier == "D2" & base$eng$quantity == "se", ]
r2 <- oracle[oracle$tier == "T2" & oracle$engine == "E1" & oracle$quantity == "se", ]
m <- merge(d2[, c("net", "label", "value")], r2[, c("net", "label", "oracle")], by = c("net", "label"))
m$ratio <- as.numeric(m$value) / m$oracle; write.csv(m, "results/descriptive_kr_se.csv", row.names = FALSE)

# Planted defects, each must lower the count of the base run
plants <- list()
rescore <- function(e) { s <- score(oracle, e); s6 <- t6_score(k6, s); rbind(s[, cols], s6[, cols]) }
bp <- sum(base$all$pass); e0 <- base$eng
# PD1 deterministic: 10 times the tolerance on the first passing T1 row
a <- base$all; i <- which(a$tier == "T1" & a$pass)[1]
e <- e0; j <- which(key_of(e) == key_of(a[i, ])); e$value[j] <- sprintf("%.17g", as.numeric(e$value[j]) + 10 * a$tol[i]); plants$PD1_perturb_10x <- rescore(e)
# PD2 drop one configuration
e <- e0[!(e0$tier == "T1" & e0$engine == "E5" & e0$net == "syn2"), ]; plants$PD2_drop_config <- rescore(e)
# PD3 engine-level: multi-arm random-effects covariance made diagonal in E4
plants$PD3_re_diag <- gate(paste0(base_tag, "-pd3"), "re_diag", NULL)$all
# PD4 engine-level: sign of the design column reversed in E2
plants$PD4_bias_sign <- gate(paste0(base_tag, "-pd4"), "bias_sign", NULL)$all
# PD5 stochastic tier: 2 times the tolerance on the first passing T6e row
a <- base$all; i <- which(a$tier == "T6e" & a$pass)[1]; a$value[i] <- a$value[i] + 2 * a$tol[i]; a$dev[i] <- abs(a$value[i] - a$oracle[i]); a$pass[i] <- a$dev[i] <= a$tol[i]
plants$PD5_stochastic_2x <- a
pd <- data.frame(plant = names(plants), base_pass = bp, plant_pass = vapply(plants, function(p) sum(p$pass), 0L), n = vapply(plants, nrow, 0L))
pd$detected <- pd$plant_pass < pd$base_pass
cat("\n== planted defects ==\n"); print(pd, row.names = FALSE)
write.csv(pd, "results/planted.csv", row.names = FALSE)
gc <- list(corpus_md5 = corpus_md5, base = base_tag, counts = counts, planted_detected = sum(pd$detected), planted_n = nrow(pd), multinma_usable = usable)
write_json(gc, "results/gate_counts.json", auto_unbox = TRUE, pretty = TRUE, digits = NA)
unlink("results/engine-*-pd*.csv")
ok <- all(pd$detected) && usable
pv <- "expected/paper_values.json"
if (file.exists(pv)) {
  ev <- fromJSON(pv)
  same <- function(nm) ev$counts[[nm]]$pass == counts[[nm]][["pass"]] && ev$counts[[nm]]$n == counts[[nm]][["n"]]
  chk <- c(corpus_md5 = identical(ev$corpus_md5, corpus_md5), vapply(names(counts), same, TRUE),
           planted = ev$planted_detected == sum(pd$detected))
  print(chk); ok <- ok && all(chk)
} else { cat("expected/paper_values.json not yet written\n"); ok <- FALSE }
cat(if (ok) "VALIDATE: all recorded counts reproduced\n" else "VALIDATE: DISCREPANCY\n")
quit(status = if (ok) 0L else 1L)
