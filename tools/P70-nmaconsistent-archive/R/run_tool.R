# P70 run the tool (nmaconsistent 876c095, sourced from tool/) and the synthetic controls on every included network.
# Usage: Rscript --vanilla R/run_tool.R <netmeta version 3.6-1|3.7-0> [outdir=results] [--descriptive]
source("R/common.R"); source("R/controls.R")
args <- commandArgs(trailingOnly = TRUE)
ver <- if (length(args) >= 1) args[1] else "3.6-1"
outdir <- if (length(args) >= 2 && !startsWith(args[2], "--")) args[2] else "results"
do_desc <- "--descriptive" %in% args
dir.create(outdir, showWarnings = FALSE, recursive = TRUE)
nmv <- load_netmeta(ver)
tool <- load_tool()
man <- read_manifest()
incl <- jsonlite::fromJSON(file.path(P70_ROOT, "expected", paste0("inclusion_", ver, ".json")), simplifyVector = FALSE)

num17 <- function(v) {
  if (is.null(v)) return("NULL")
  if (!is.numeric(v) && !is.logical(v)) return(paste0("<", class(v)[1], ">"))
  if (length(v) != 1) return(paste0("<length ", length(v), ">"))
  if (is.na(v)) return("NA")
  sprintf("%.17g", as.numeric(v))
}
timed <- function(expr, limit = 300) {
  setTimeLimit(elapsed = limit, transient = TRUE); on.exit(setTimeLimit(elapsed = Inf), add = TRUE)
  t0 <- proc.time()[["elapsed"]]
  r <- tryCatch(list(status = "ok", value = quiet(expr), message = ""),
                error = function(e) list(status = if (grepl("time limit", conditionMessage(e))) "timeout" else "error",
                                         value = NULL, message = gsub("[\r\n]+", " ", conditionMessage(e))))
  r$seconds <- proc.time()[["elapsed"]] - t0; r
}
raw <- list(); rr <- function(who, net, call, status, msg, item, t1, t2, q, v)
  raw[[length(raw) + 1]] <<- data.frame(who = who, network = net, call = call, status = status, message = msg, item = item,
                                        t1 = t1, t2 = t2, quantity = q, value = v, stringsAsFactors = FALSE)
emit <- function(who, net, lgh_status, lgh_msg, lgh, bs_status, bs_msg, bs) {
  if (lgh_status != "ok") rr(who, net, "local_global_hybrid", lgh_status, lgh_msg, "", "", "", "", "") else {
    s1 <- lgh$stage1
    for (q in c("statistic", "df", "p_value")) rr(who, net, "local_global_hybrid", "ok", "", "stage1", "", "", q, num17(s1[[q]]))
    s2 <- lgh$stage2
    if (is.null(s2) || !is.data.frame(s2) || nrow(s2) == 0) rr(who, net, "local_global_hybrid", "ok", "", "stage2_empty", "", "", "", "")
    else for (i in seq_len(nrow(s2))) for (q in c("direct", "direct_se", "indirect", "indirect_se", "difference", "z_statistic", "p_value"))
      rr(who, net, "local_global_hybrid", "ok", "", "stage2", as.character(s2$treat1[i]), as.character(s2$treat2[i]), q, num17(s2[[q]][i]))
  }
  if (bs_status != "ok") rr(who, net, "bootstrap_inconsistency", bs_status, bs_msg, "", "", "", "", "")
  else rr(who, net, "bootstrap_inconsistency", "ok", "", "observed", "", "", "observed_statistic", num17(bs$observed_statistic))
}
desc <- list(); timing <- list()
for (e in man) {
  if (!isTRUE(incl[[e$id]]$included)) next
  x <- suppressWarnings(build_network(e))
  # tool
  set.seed(SEED0)
  a <- timed(tool$local_global_hybrid(x, alpha = 0.05, alpha_allocation = 0.5, p_adjust = "hochberg", min_n_studies = 1, include_all = TRUE))
  set.seed(SEED0)
  b <- timed(tool$bootstrap_inconsistency(x, B = 2, inconsistency_type = "global", seed = SEED0))
  emit("tool", e$id, a$status, a$message, a$value, b$status, b$message, b$value)
  timing[[length(timing) + 1]] <- data.frame(network = e$id, call = c("local_global_hybrid", "bootstrap_inconsistency"),
                                             seconds = c(a$seconds, b$seconds))
  # controls (synthetic)
  cc <- control_correct(x); emit("__control_correct", e$id, "ok", "", cc, "ok", "", cc)
  for (m in names(MUTANTS)) { mm <- control_mutant(x, m); emit(paste0("__control_", m), e$id, "ok", "", mm, "ok", "", mm) }
  # descriptive (PREREG 6), primary version only
  if (do_desc && (e$kind == "R" || isTRUE(e$seed == 1))) {
    calls <- list(kl_inconsistency = quote(tool$kl_inconsistency(x, n_permutations = 200)),
                  sid_inconsistency = quote(tool$sid_inconsistency(x)),
                  gnn_inconsistency = quote(tool$gnn_inconsistency(x)),
                  contrast_inconsistency = quote(tool$contrast_inconsistency(x, estimation_method = "frequentist")))
    if (e$kind == "R") calls$ensemble_nma <- quote(tool$ensemble_nma(x, n_bootstrap = 50))
    for (nm in names(calls)) {
      set.seed(SEED0); r <- timed(eval(calls[[nm]]), limit = 120)
      v <- r$value; nflag <- NA_character_
      if (r$status == "ok") nflag <- switch(nm,
        kl_inconsistency = sprintf("loops tested %s, flagged %d", num17(v$n_loops_tested), length(v$flagged_loops)),
        sid_inconsistency = sprintf("modes %s, flagged edges %d", num17(v$n_modes), length(v$flagged_edges)),
        gnn_inconsistency = paste(names(v), collapse = ";"),
        contrast_inconsistency = sprintf("flagged contrasts %d", length(v$flagged_contrasts)),
        ensemble_nma = sprintf("ICS>0 pairs %d", sum(v$ics_matrix > 0) / 2))
      desc[[length(desc) + 1]] <- data.frame(network = e$id, kind = e$kind, method = nm, status = r$status,
                                             message = r$message, summary = nflag, stringsAsFactors = FALSE)
      timing[[length(timing) + 1]] <- data.frame(network = e$id, call = nm, seconds = r$seconds)
    }
  }
  cat(".")
}
cat("\n")
rawdf <- do.call(rbind, raw)
write.csv(rawdf[rawdf$who == "tool", ], file.path(outdir, paste0("tool_raw_", ver, ".csv")), row.names = FALSE)
write.csv(rawdf[rawdf$who != "tool", ], file.path(outdir, paste0("control_raw_", ver, ".csv")), row.names = FALSE)
write.csv(do.call(rbind, timing), file.path(outdir, paste0("timing_", ver, ".csv")), row.names = FALSE)
if (do_desc) write.csv(do.call(rbind, desc), file.path(outdir, "descriptive.csv"), row.names = FALSE)
cat("tool raw rows", sum(rawdf$who == "tool"), "control raw rows", sum(rawdf$who != "tool"), "netmeta", nmv, "\n")
