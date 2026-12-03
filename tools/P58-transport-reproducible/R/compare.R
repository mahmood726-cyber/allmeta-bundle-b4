# compare_pages(capture, ref, corpus) and compare_mte(capture, ref, corpus) -> data.frame of checks
# (tier, config, quantity, app, ref, pass). Tolerance rule and exceptions: PREREG.md "Tolerance".
.ck <- new.env()
.ck$rows <- list()
.ck$amended <- TRUE
amended <- function() isTRUE(.ck$amended)   # FALSE = score exactly as pre-registered (before A8)
add_check <- function(tier, config, quantity, app, ref, tol = TOL, exact = FALSE) {
  if (exact || is.logical(ref) || is.character(ref)) {
    pass <- !is.null(app) && length(app) == 1 && !is.null(ref) && identical(as.character(app), as.character(ref))
  } else pass <- close_enough(app, ref, tol)
  fmt <- function(v) if (is.null(v)) "NULL" else if (is.numeric(v)) formatC(v, digits = 17, format = "g") else as.character(v)
  .ck$rows[[length(.ck$rows) + 1]] <- data.frame(tier = tier, config = config, quantity = quantity, app = fmt(app)[1], ref = fmt(ref)[1], pass = isTRUE(pass), stringsAsFactors = FALSE)
}
take <- function() { d <- do.call(rbind, .ck$rows); .ck$rows <- list(); if (is.null(d)) data.frame(tier = character(), config = character(), quantity = character(), app = character(), ref = character(), pass = logical()) else d }
g <- function(x, ...) { for (k in list(...)) { if (is.null(x)) return(NULL); x <- x[[k]] }; x }

compare_pages <- function(cap, ref, corpus) {
  ## Tier A1
  for (c in corpus$at) {
    r <- ref$at[[c$id]]; a <- cap$at[[c$id]]
    if (is.null(a)) { add_check("A1-AT", c$id, "configuration captured", "absent", "present"); next }
    if (isTRUE(r$refused)) { add_check("A1-AT", c$id, "refusal", isTRUE(a$refused), TRUE); next }
    if (isTRUE(a$refused)) { add_check("A1-AT", c$id, "refusal", TRUE, FALSE); next }
    x <- a$result
    for (q in c("k", "tau2", "q", "df", "trialMean", "shift")) add_check("A1-AT", c$id, q, x[[q]], r[[q]])
    for (blk in c("slope", "atTrialMean", "transported")) for (q in names(r[[blk]])) add_check("A1-AT", c$id, paste0(blk, ".", q), g(x, blk, q), r[[blk]][[q]])
    add_check("A1-AT", c$id, "sensitivity.biasToNull", g(x, "sensitivity", "biasToNull"), r$sensitivity$biasToNull)
    add_check("A1-AT", c$id, "sensitivity.significant", g(x, "sensitivity", "significant"), r$sensitivity$significant)
  }
  ## Tier A2
  for (c in corpus$tn) {
    r <- ref$tn[[c$id]]; a <- cap$tn[[c$id]]
    if (is.null(a)) { add_check("A2-TN", c$id, "configuration captured", "absent", "present"); next }
    if (isTRUE(r$refused)) { add_check("A2-TN", c$id, "refusal", isTRUE(a$refused), TRUE); next }
    if (isTRUE(r$multiarm)) {
      ok <- isTRUE(a$refused)
      if (!ok) {
        x <- a$result$source
        nm <- suppressWarnings(netmeta(TE = sapply(c$rows, `[[`, "yi"), seTE = sapply(c$rows, `[[`, "sei"), treat1 = sapply(c$rows, `[[`, "trtB"),
          treat2 = sapply(c$rows, `[[`, "trtA"), studlab = sapply(c$rows, `[[`, "study"), tau.preset = sqrt(x$tau2), common = FALSE, reference.group = c$ref))
        ok <- all(sapply(names(x$effects), function(t) close_enough(x$effects[[t]]$se, nm$seTE.random[t, c$ref]) && close_enough(x$effects[[t]]$estimate, nm$TE.random[t, c$ref])))
      }
      add_check("A2-TN", c$id, "multi-arm: refused or equal to netmeta multi-arm", ok, TRUE); next
    }
    if (isTRUE(r$outside) && isTRUE(a$refused) && amended()) {   # PREREG A8 (post hoc)
      add_check("A2-TN", c$id, "outside hull: refused, stating that balancing did not converge (A8)", grepl("did not converge", a$message, fixed = TRUE), TRUE); next
    }
    ne <- isTRUE(r$transported$not_estimable)        # PREREG A3
    if (ne && isTRUE(a$refused)) { add_check("A2-TN", c$id, "transported fit not estimable: refused", TRUE, TRUE); next }
    if (isTRUE(a$refused)) { add_check("A2-TN", c$id, "refusal", TRUE, FALSE); next }
    x <- a$result
    if (ne) add_check("A2-TN", c$id, "transported fit not estimable: refused", FALSE, TRUE)
    if (isTRUE(r$outside)) {
      add_check("A2-TN", c$id, "transport.converged", g(x, "transport", "converged"), FALSE)
      add_check("A2-TN", c$id, "caution", x$caution, TRUE); next
    }
    tr <- x$transport
    for (i in seq_along(r$weights)) add_check("A2-TN", c$id, sprintf("weights[%d]", i), g(tr, "weights", i), r$weights[[i]])
    for (q in c("ess", "essRatio", "n", "maxImbalance")) add_check("A2-TN", c$id, paste0("transport.", q), tr[[q]], r[[q]])
    add_check("A2-TN", c$id, "transport.converged", tr$converged, TRUE)
    for (k in names(r$achieved)) add_check("A2-TN", c$id, paste0("achieved.", k), g(tr, "achieved", k), r$achieved[[k]])
    add_check("A2-TN", c$id, "caution", x$caution, r$caution)
    for (side in if (ne) "source" else c("source", "transported")) {
      rs <- r[[side]]; xs <- x[[side]]; trts <- unlist(rs$treatments); at <- unlist(xs$treatments)
      for (q in c("tau2", "Q", "df", "tCrit")) add_check("A2-TN", c$id, paste0(side, ".", q), xs[[q]], rs[[q]])
      for (t in trts) for (q in c("estimate", "se", "ciLo", "ciHi")) add_check("A2-TN", c$id, sprintf("%s.effects[%s].%s", side, t, q), g(xs, "effects", t, q), rs$effects[[t]][[q]])
      for (i in seq_along(trts)) for (j in seq_along(trts)) if (i != j) {
        ai <- match(trts[i], at); aj <- match(trts[j], at)
        for (q in c("estimate", "se", "ciLo", "ciHi")) add_check("A2-TN", c$id, sprintf("%s.league[%s,%s].%s", side, trts[i], trts[j], q),
          if (is.na(ai) || is.na(aj)) NULL else g(xs, "league", ai, aj, q), rs$league[[i]][[j]][[q]])
      }
      for (t in trts) add_check("A2-TN", c$id, sprintf("%s.pScore[%s]", side, t), g(xs, "pScore", t), rs$pScore[[t]])
    }
    for (s in r$shifts) { hit <- Filter(function(z) identical(z$treatment, s$treatment), x$shifts)
      add_check("A2-TN", c$id, sprintf("shifts[%s].delta", s$treatment), if (length(hit)) hit[[1]]$delta else NULL, s$delta) }
  }
  take()
}

compare_mte <- function(cap, ref, corpus) {
  row_cmp <- function(id, what, arows, rrows, fields, tolf = function(f) TOL) {
    if (length(arows) != length(rrows)) { add_check("A3-MTE", id, paste(what, "row count"), length(arows), length(rrows)); return() }
    for (i in seq_along(rrows)) for (f in fields) if (f %in% names(rrows[[i]]))
      add_check("A3-MTE", id, sprintf("%s[%d].%s", what, i, f), arows[[i]][[f]], rrows[[i]][[f]], tol = tolf(f))
  }
  for (c in corpus$mte) {
    r <- ref$mte[[c$id]]; a <- cap[[c$id]]
    if (is.null(a)) { add_check("A3-MTE", c$id, "configuration captured", "absent", "present"); next }
    if (isTRUE(r$refused)) { add_check("A3-MTE", c$id, "refusal", isTRUE(a$refused), TRUE); next }
    if (c$kind == "na" && isTRUE(a$refused)) { add_check("A3-MTE", c$id, "missing moderators: refused or equal to complete cases", TRUE, TRUE); next }
    if (isTRUE(a$refused)) { add_check("A3-MTE", c$id, "refusal", TRUE, FALSE); next }
    if (c$kind == "na") add_check("A3-MTE", c$id, "missing moderators: complete cases used (k)", a$k_used, r$k_used)
    for (q in c("pooled_mean", "tau2_baseline", "tau2_transport", "r2_meta")) add_check("A3-MTE", c$id, q, a[[q]], r[[q]])
    row_cmp(c$id, "coefficients", a$coefficients, r$coefficients, c("estimate", "se", "lci", "uci"))
    row_cmp(c$id, "target_estimates", a$target_estimates, r$target_estimates,
            c("transported_mean", "lci", "uci", "lpi", "upi", "transported_mean_bt", "lci_bt", "uci_bt", "lpi_bt", "upi_bt", "delta_vs_pooled"))
    row_cmp(c$id, "overlap_checks", a$overlap_checks, r$overlap_checks, c("study_min", "study_max", "outside_support", "distance_to_support"))
    row_cmp(c$id, "extrapolation_scores", a$extrapolation_scores, r$extrapolation_scores, c("mahalanobis_d2", "extrapolation_flag", "extrapolation_severity"),
            tolf = function(f) if (f == "mahalanobis_d2") 1e-6 else TOL)
    row_cmp(c$id, "transport_gaps", a$transport_gaps, r$transport_gaps, c("predicted_study_effect", "transport_gap"))
    row_cmp(c$id, "loo_detail", a$loo_detail, r$loo_detail, c("estimate"))
    asum <- a$loo_summary; for (s in r$loo_summary) { hit <- Filter(function(z) identical(z$term, s$term), asum)
      for (f in c("max_abs_delta", "median_abs_delta", "fits_failed")) add_check("A3-MTE", c$id, sprintf("loo_summary[%s].%s", s$term, f), if (length(hit)) hit[[1]][[f]] else NULL, s[[f]]) }
    if (!is.null(r$bias_sensitivity)) row_cmp(c$id, "bias_sensitivity", a$bias_sensitivity, r$bias_sensitivity, c("transported_mean", "lci", "uci", "studies_remaining"))
  }
  take()
}
