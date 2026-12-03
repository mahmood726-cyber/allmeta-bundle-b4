# P70 POST HOC (PREREG A5): package computations with the pre-registered errors avoided. Never gated.
# Usage: Rscript --vanilla R/posthoc.R [version=3.6-1] [outdir=results]
source("R/common.R")
args <- commandArgs(trailingOnly = TRUE)
ver <- if (length(args) >= 1) args[1] else "3.6-1"; outdir <- if (length(args) >= 2) args[2] else "results"
nmv <- load_netmeta(ver); tool <- load_tool(); man <- read_manifest()
incl <- jsonlite::fromJSON(file.path("expected", paste0("inclusion_", ver, ".json")), simplifyVector = FALSE)
ref <- read.csv(file.path("expected", paste0("ref_N_", ver, ".csv")), colClasses = "character"); ref$v <- as.numeric(ref$value)
R <- function(net, item, t1, t2, q) { v <- ref$v[ref$network == net & ref$item == item & ref$t1 == t1 & ref$t2 == t2 & ref$quantity == q]; if (length(v)) v[1] else NA_real_ }
num <- function(v) if (is.null(v) || length(v) != 1 || !is.numeric(v) || is.na(v)) NA_real_ else as.numeric(v)
txt <- function(v) if (is.null(v)) "NULL" else if (length(v) != 1) paste0("<length ", length(v), ">") else if (is.na(v)) "NA" else sprintf("%.17g", as.numeric(v))
out <- list(); add <- function(part, net, t1, t2, q, refv, val, status, msg = "") {
  st <- if (status != "ok") status else if (is.na(num(val))) "fail" else if (within_tol(num(val), refv)) "pass" else "fail"
  out[[length(out) + 1]] <<- data.frame(part = part, network = net, t1 = t1, t2 = t2, quantity = q, reference = sprintf("%.17g", refv),
    tool = if (status == "ok") txt(val) else "", status = st, message = msg,
    absdiff = if (status == "ok" && !is.na(num(val))) sprintf("%.3e", abs(num(val) - refv)) else "", stringsAsFactors = FALSE) }
tc <- function(expr) tryCatch(list(ok = TRUE, v = quiet(expr)), error = function(e) list(ok = FALSE, m = gsub("[\r\n]+", " ", conditionMessage(e))))
for (e in man) {
  if (!isTRUE(incl[[e$id]]$included)) next
  x <- suppressWarnings(build_network(e)); net <- e$id
  qb <- R(net, "Qdecomp", "", "", "Q_between"); db <- R(net, "Qdecomp", "", "", "df_between"); pb <- R(net, "Qdecomp", "", "", "p_between")
  # P1 defaults
  set.seed(SEED0); r <- tc(tool$local_global_hybrid(x))
  if (!r$ok) add("P1", net, "", "", "call", NA, NULL, "error", r$m) else {
    s1 <- r$v$stage1; add("P1", net, "", "", "statistic", qb, s1$statistic, "ok"); add("P1", net, "", "", "df", db, s1$df, "ok")
    add("P1", net, "", "", "p_value", pb, s1$p_value, "ok")
    add("P1", net, "", "", "stage1_test_label", NA, NULL, "info", s1$test)
    add("P1", net, "", "", "stage2_ran", NA, NULL, "info", as.character(!is.null(r$v$stage2))) }
  # P2 bootstrap without progress bar
  set.seed(SEED0); r <- tc(tool$bootstrap_inconsistency(x, B = 2, inconsistency_type = "global", seed = SEED0, progress = FALSE))
  if (!r$ok) add("P2", net, "", "", "call", NA, NULL, "error", r$m) else {
    add("P2", net, "", "", "observed_statistic", qb, r$v$observed_statistic, "ok")
    add("P2", net, "", "", "valid_bootstraps", NA, NULL, "info", sprintf("%s of %s", txt(r$v$n_bootstraps), txt(r$v$n_requested))) }
  # P3 internal stage-1 test
  r <- tc(tool$run_global_inconsistency_test(x, 0.025))
  if (!r$ok) add("P3", net, "", "", "call", NA, NULL, "error", r$m) else {
    add("P3", net, "", "", "statistic", qb, r$v$statistic, "ok"); add("P3", net, "", "", "df", db, r$v$df, "ok")
    add("P3", net, "", "", "p_value", pb, r$v$p_value, "ok"); add("P3", net, "", "", "test_label", NA, NULL, "info", r$v$test) }
  # P4 internal node split per comparison
  rs <- ref[ref$network == net & ref$item == "split_common" & ref$quantity == "direct", ]; seen <- character(0)
  for (i in seq_len(nrow(rs))) { a <- rs$t1[i]; b <- rs$t2[i]; u <- paste(sort(c(a, b)), collapse = "|"); if (u %in% seen) next; seen <- c(seen, u)
    r <- tc(tool$perform_nodesplit(x, a, b))
    for (q in c("direct", "direct_se", "indirect", "indirect_se", "difference", "z_statistic", "p_value"))
      if (!r$ok) add("P4", net, a, b, q, R(net, "split_common", a, b, q), NULL, "error", r$m) else
        add("P4", net, a, b, q, R(net, "split_common", a, b, q), r$v[[q]], "ok") }
  cat(".")
}
cat("\n")
o <- do.call(rbind, out)
write.csv(o, file.path(outdir, paste0("posthoc_checks_", ver, ".csv")), row.names = FALSE)
sc <- o[o$status != "info", ]; print(table(paste(sc$part, sc$quantity), sc$status))
print(table(o$message[o$status == "info"], o$part[o$status == "info"]))
print(unique(o$message[o$status == "error"]))
