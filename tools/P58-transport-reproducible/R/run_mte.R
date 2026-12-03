# Rscript --no-environ R/run_mte.R <original|fixed>
# Sources the metaTransportEngine R files of app/<variant> and records fit_transport_engine() output for every Tier A3
# configuration. No statistics are computed here beyond what the package computes.
source("R/common.R")
check_versions()
variant <- commandArgs(TRUE)[1]
stopifnot(variant %in% c("original", "fixed"))
env <- new.env()
for (f in c("common.R", "frequentist_engine.R")) sys.source(file.path("app", variant, "metaTransportEngine", "R", f), envir = env)
corpus <- read_json1("corpus/corpus.json")
as_df <- function(l) as.data.frame(lapply(l, function(col) sapply(col, function(v) if (is.null(v)) NA else v)), stringsAsFactors = FALSE)
df_rows <- function(d) if (is.null(d)) NULL else lapply(seq_len(nrow(d)), function(i) as.list(d[i, , drop = FALSE]))
out <- list(app = variant)
for (c in corpus$mte) {
  dat <- as_df(c$dat); tg <- as_df(c$targets)
  warns <- character(0)
  res <- tryCatch(withCallingHandlers(
    env$fit_transport_engine(dat = dat, targets = tg, moderators = unlist(c$moderators), effect_scale = c$effect_scale,
                             method = c$method, rob_col = c$rob_col),
    warning = function(w) { warns <<- c(warns, conditionMessage(w)); invokeRestart("muffleWarning") }),
    error = function(e) e)
  if (inherits(res, "error")) { out[[c$id]] <- list(refused = TRUE, message = conditionMessage(res), warnings = warns); next }
  out[[c$id]] <- list(refused = FALSE, warnings = warns,
    pooled_mean = res$pooled_mean, tau2_baseline = res$baseline_fit$tau2, tau2_transport = res$transport_fit$tau2,
    k_used = res$transport_fit$k,
    coefficients = df_rows(res$coefficients), target_estimates = df_rows(res$target_estimates),
    overlap_checks = df_rows(res$overlap_checks), extrapolation_scores = df_rows(res$extrapolation_scores),
    transport_gaps = df_rows(res$transport_gaps), loo_detail = df_rows(res$leave_one_out$detail),
    loo_summary = df_rows(res$leave_one_out$summary), r2_meta = res$heterogeneity$r2_meta,
    bias_sensitivity = df_rows(res$bias_sensitivity))
}
dir.create("captured", showWarnings = FALSE)
write_json17(out, file.path("captured", paste0("mte-", variant, ".json")))
cat(sprintf("captured %d MTE configurations from app/%s\n", length(corpus$mte), variant))
