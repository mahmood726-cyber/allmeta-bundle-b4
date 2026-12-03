# P70 scorer (PREREG 4): tool and controls vs Reference N, families A1-A3.
# Usage: Rscript --vanilla R/score.R <netmeta version> [resultsdir=results] [expecteddir=expected]
source("R/common.R"); source("R/controls.R")
args <- commandArgs(trailingOnly = TRUE)
ver <- if (length(args) >= 1) args[1] else "3.6-1"
rdir <- if (length(args) >= 2) args[2] else "results"
edir <- if (length(args) >= 3) args[3] else "expected"
ref <- read.csv(file.path(edir, paste0("ref_N_", ver, ".csv")), stringsAsFactors = FALSE, colClasses = "character")
ref$v <- as.numeric(ref$value)
incl <- jsonlite::fromJSON(file.path(edir, paste0("inclusion_", ver, ".json")), simplifyVector = FALSE)
raw <- rbind(read.csv(file.path(rdir, paste0("tool_raw_", ver, ".csv")), stringsAsFactors = FALSE, colClasses = "character"),
             read.csv(file.path(rdir, paste0("control_raw_", ver, ".csv")), stringsAsFactors = FALSE, colClasses = "character"))
raw[is.na(raw)] <- ""
key <- function(...) paste(..., sep = "\r")
refidx <- setNames(ref$v, key(ref$network, ref$item, ref$t1, ref$t2, ref$quantity))
R <- function(net, item, t1, t2, q) refidx[[key(net, item, t1, t2, q)]]

out <- list(); extra <- list()
chk <- function(who, fam, net, t1, t2, q, refv, toolv, status_call, exact = FALSE) {
  tv <- if (is.null(toolv)) NA_real_ else suppressWarnings(as.numeric(toolv))
  st <- if (status_call != "ok") status_call else if (is.null(toolv) || is.na(tv) || !is.finite(tv)) "fail" else
    if (exact) (if (tv == refv) "pass" else "fail") else if (within_tol(tv, refv)) "pass" else "fail"
  out[[length(out) + 1]] <<- data.frame(who = who, family = fam, network = net, t1 = t1, t2 = t2, quantity = q,
    reference = sprintf("%.17g", refv), tool = if (is.null(toolv)) "<none>" else toolv, status = st,
    absdiff = if (!is.na(tv) && is.finite(tv)) sprintf("%.3e", abs(tv - refv)) else "", stringsAsFactors = FALSE)
}
for (who in unique(raw$who)) for (net in names(incl)) {
  if (!isTRUE(incl[[net]]$included)) next
  rw <- raw[raw$who == who & raw$network == net, ]
  lg <- rw[rw$call == "local_global_hybrid", ]; bs <- rw[rw$call == "bootstrap_inconsistency", ]
  lst <- if (nrow(lg) && lg$status[1] != "ok") lg$status[1] else "ok"
  bst <- if (nrow(bs) && bs$status[1] != "ok") bs$status[1] else "ok"
  # A1
  for (q in c("statistic", "df", "p_value")) {
    rq <- c(statistic = "Q_between", df = "df_between", p_value = "p_between")[[q]]
    tv <- lg$value[lg$item == "stage1" & lg$quantity == q]; tv <- if (length(tv)) tv[1] else NULL
    chk(who, "A1", net, "", "", q, R(net, "Qdecomp", "", "", rq), tv, lst, exact = q == "df")
  }
  # A2: one reference row set per unordered comparison (stored orientation = first in ref)
  rs <- ref[ref$network == net & ref$item == "split_common" & ref$quantity == "direct", ]
  seen <- character(0); s2 <- lg[lg$item == "stage2", ]
  used <- rep(FALSE, nrow(s2))
  for (i in seq_len(nrow(rs))) {
    a <- rs$t1[i]; b <- rs$t2[i]; u <- paste(sort(c(a, b)), collapse = "\r")
    if (u %in% seen) next; seen <- c(seen, u)
    hit <- which((s2$t1 == a & s2$t2 == b) | (s2$t1 == b & s2$t2 == a))
    for (q in c("direct", "direct_se", "indirect", "indirect_se", "difference", "z_statistic", "p_value")) {
      if (lst != "ok") { chk(who, "A2", net, a, b, q, R(net, "split_common", a, b, q), NULL, lst); next }
      h <- hit[s2$quantity[hit] == q]
      if (!length(h)) { chk(who, "A2", net, a, b, q, R(net, "split_common", a, b, q), NULL, "missing"); next }
      h <- h[1]; used[h] <- TRUE
      chk(who, "A2", net, s2$t1[h], s2$t2[h], q, R(net, "split_common", s2$t1[h], s2$t2[h], q), s2$value[h], "ok")
    }
  }
  if (nrow(s2)) extra[[length(extra) + 1]] <- data.frame(who = who, network = net, stage2_values = nrow(s2),
                                                          unmatched_values = sum(!used))
  # A3
  tv <- bs$value[bs$item == "observed"]; tv <- if (length(tv)) tv[1] else NULL
  chk(who, "A3", net, "", "", "observed_statistic", R(net, "Qdecomp", "", "", "Q_between"), tv, bst)
}
ck <- do.call(rbind, out)
ck <- ck[order(ck$who, ck$family, ck$network, ck$t1, ck$t2, ck$quantity), ]
write.csv(ck[ck$who == "tool", -1], file.path(rdir, paste0("checks_", ver, ".csv")), row.names = FALSE)
write.csv(ck[ck$who != "tool", ], file.path(rdir, paste0("control_checks_", ver, ".csv")), row.names = FALSE)
if (length(extra)) write.csv(do.call(rbind, extra), file.path(rdir, paste0("stage2_extra_", ver, ".csv")), row.names = FALSE)
tab <- as.data.frame.matrix(table(paste(ck$who, ck$family), factor(ck$status, levels = c("pass", "fail", "error", "missing", "timeout"))))
tab <- cbind(who_family = rownames(tab), tab, n = rowSums(tab))
write.csv(tab, file.path(rdir, paste0("summary_", ver, ".csv")), row.names = FALSE)
mut <- do.call(rbind, lapply(names(MUTANTS), function(m) {
  w <- ck[ck$who == paste0("__control_", m), ]; tf <- strsplit(MUTANTS[[m]], ",")[[1]]
  data.frame(defect = m, target = MUTANTS[[m]], fails_in_target = sum(w$status != "pass" & w$family %in% tf),
             total_fails = sum(w$status != "pass"), detected = sum(w$status != "pass" & w$family %in% tf) > 0)
}))
write.csv(mut, file.path(rdir, paste0("mutants_", ver, ".csv")), row.names = FALSE)
print(tab, row.names = FALSE); print(mut, row.names = FALSE)
