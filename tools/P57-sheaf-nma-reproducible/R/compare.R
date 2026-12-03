# Scores one Scope A capture and one Scope B capture against refs/oracle.json (PREREG checks A1-A6, B1-B3).
# compare(capA, capB, ref, corpus) -> data.frame(check, network, item, app, ref, pass)
compare <- function(capA, capB, ref, corpus, amended = TRUE) {
  out <- list(); add <- function(check, net, item, app, refv, pass)
    out[[length(out) + 1]] <<- data.frame(check = check, network = net, item = item, app = as.numeric(app %||% NA),
                                         ref = as.numeric(refv %||% NA), pass = isTRUE(pass), stringsAsFactors = FALSE)
  num <- function(x) if (is.null(x)) NA_real_ else as.numeric(x)
  orient <- function(lst, a, b) {        # value for (a,b) from a list of {treat1,treat2,resid}; sign-flipped if reversed
    for (e in lst) { if (e$treat1 == a && e$treat2 == b) return(num(e$resid)); if (e$treat1 == b && e$treat2 == a) return(-num(e$resid)) }
    NA_real_ }
  for (net in corpus$networks) {
    id <- net$id; A <- capA$networks[[id]]; B <- capB$networks[[id]]; R <- ref[[id]]
    nrow_net <- length(net$rows)
    if (net$expect == "refuse") {
      add("A6", id, "validate_network raises", NA, NA, !is.null(A) && !isTRUE(A$validate$ok))
      add("A6", id, "gii raises", num(A$gii$value), NA, !is.null(A) && !isTRUE(A$gii$ok))
      bref <- !is.null(B) && (!isTRUE(B$ok) || !is.finite(num(B$gii)))
      add("B3", id, "page refuses", num(B$gii), NA, bref)
      next
    }
    if (is.null(R)) { add("COVERAGE", id, "oracle missing", NA, NA, FALSE); next }
    if (isTRUE(R$refused)) {
      if (!amended) { add("COVERAGE", id, "oracle refused (pre-registered: unscorable)", NA, NA, FALSE); next }
      # PREREG A3 (post hoc): netmeta refuses this input (e.g. a study with an incomplete set of comparisons), so the app
      # passes only if it refuses too; one check per scope.
      add("A7", id, "app refuses an input netmeta refuses", num(A$gii$value), NA, !is.null(A) && !isTRUE(A$gii$ok))
      add("B4", id, "page refuses an input netmeta refuses", num(B$gii), NA, !is.null(B) && (!isTRUE(B$ok) || !is.finite(num(B$gii))))
      next
    }
    multi <- R$n_multiarm > 0
    ## Scope A
    if (is.null(A)) { add("COVERAGE", id, "Scope A capture missing", NA, NA, FALSE) } else {
      refusedA <- !isTRUE(A$gii$ok)
      add("A1", id, "GII = netmeta Q", num(A$gii$value), R$Q, (multi && refusedA) || close_enough(num(A$gii$value), R$Q))
      rr <- num(unlist(R$resid_row)); ar <- if (isTRUE(A$residuals$ok)) num(unlist(A$residuals$value)) else rep(NA, nrow_net)
      for (i in seq_len(nrow_net)) add("A2", id, paste0("row ", i), ar[i], rr[i], (multi && refusedA) || close_enough(ar[i], rr[i]))
      okD <- isTRUE(A$dbt$ok); dv <- A$dbt$value
      add("A4", id, "DBT chi2 = between-designs Q", if (okD) dv$chi2 else NA, R$Q_between, (multi && !okD) || (okD && close_enough(num(dv$chi2), R$Q_between)))
      add("A4", id, "DBT df = between-designs df", if (okD) dv$df else NA, R$df_between, (multi && !okD) || (okD && num(dv$df) == num(R$df_between)))
      pb <- num(R$p_between)
      add("A4", id, "DBT p = between-designs p", if (okD) dv$p_value else NA, pb,
          (multi && !okD) || (okD && (if (is.finite(pb)) close_enough(num(dv$p_value), pb) else !is.finite(num(dv$p_value)))))
      if (!multi) {
        add("A5", id, "pooled GII = between-designs Q", num(A$pooled_gii$value), R$Q_between, close_enough(num(A$pooled_gii$value), R$Q_between))
        pr <- if (isTRUE(A$pooled_residuals$ok)) A$pooled_residuals$value else list()
        for (s in R$netsplit) { z <- num(s$z); pc <- num(s$prop_common); if (!is.finite(z)) next
          r <- orient(pr, s$treat1, s$treat2)
          add("A3", id, paste(s$treat1, s$treat2, sep = " vs "), abs(r) / sqrt(1 - pc), abs(z), close_enough(abs(r) / sqrt(1 - pc), abs(z))) }
      }
    }
    ## Scope B
    if (is.null(B)) { add("COVERAGE", id, "Scope B capture missing", NA, NA, FALSE) } else {
      refusedB <- !isTRUE(B$ok) || !is.finite(num(B$gii))
      bq <- if (refusedB) NA else num(B$gii) * num(B$df)
      add("B1", id, "page GII x df = between-designs Q", bq, R$Q_between, (multi && refusedB) || close_enough(bq, R$Q_between))
      for (p in R$pooled) { v <- if (refusedB) NA else orient(B$edges, p$treat1, p$treat2)
        add("B2", id, paste(p$treat1, p$treat2, sep = " vs "), v, p$resid, (multi && refusedB) || close_enough(v, num(p$resid))) }
    }
  }
  do.call(rbind, out)
}
`%||%` <- function(a, b) if (is.null(a)) b else a
