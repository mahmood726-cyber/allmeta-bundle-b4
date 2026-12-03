# P70 references (PREREG 2, 5): Reference N (netmeta decomp.design + netsplit), Reference U (base R, two-arm grid),
# self-checks S1/S2, denominators. Reads no package (tool) code.
# Usage: Rscript --vanilla R/reference.R <netmeta version 3.6-1|3.7-0> [outdir]
source("R/common.R")
args <- commandArgs(trailingOnly = TRUE)
ver <- if (length(args) >= 1) args[1] else "3.6-1"
outdir <- if (length(args) >= 2) args[2] else "expected"
dir.create(outdir, showWarnings = FALSE, recursive = TRUE)
nmv <- load_netmeta(ver)
man <- read_manifest()

acc <- new.env(); acc$n <- 0L; acc$m <- matrix("", 200000, 5); acc$v <- numeric(200000); incl <- list()
add <- function(net, item, t1, t2, q, v) { acc$n <- acc$n + 1L; acc$m[acc$n, ] <- c(net, item, t1, t2, q); acc$v[acc$n] <- v }
pair_lookup <- function(x) {
  tr <- x$trts; g <- expand.grid(a = tr, b = tr, stringsAsFactors = FALSE); g <- g[g$a != g$b, ]
  setNames(lapply(seq_len(nrow(g)), function(i) c(g$a[i], g$b[i])), paste(g$a, g$b, sep = x$sep.trts))
}
s2_fail <- 0L; s2_n <- 0L
for (e in man) {
  x <- tryCatch(suppressWarnings(build_network(e)), error = function(err) err)
  if (inherits(x, "error")) { incl[[e$id]] <- list(included = FALSE, reason = paste("netmeta error:", conditionMessage(x))); next }
  dd <- decomp.design(x); qd <- dd$Q.decomp
  dfb <- qd["Between designs", "df"]
  if (!(dfb > 0)) { incl[[e$id]] <- list(included = FALSE, reason = "between-designs df = 0 (no inconsistency df)"); next }
  ns <- netsplit(x)
  lk <- pair_lookup(x)
  keep <- which(!is.na(ns$direct.common$TE) & !is.na(ns$indirect.common$TE))
  incl[[e$id]] <- list(included = TRUE, kind = e$kind, n_studies = x$k, n_treatments = x$n, n_designs = length(unique(x$designs)),
                       multiarm = sum(x$multiarm) > 0, n_split = length(keep), tau2 = x$tau2)
  for (r in c("Total", "Within designs", "Between designs")) {
    nm <- c(Total = "total", `Within designs` = "within", `Between designs` = "between")[[r]]
    add(e$id, "Qdecomp", "", "", paste0("Q_", nm), qd[r, "Q"]); add(e$id, "Qdecomp", "", "", paste0("df_", nm), qd[r, "df"])
    add(e$id, "Qdecomp", "", "", paste0("p_", nm), qd[r, "pval"])
  }
  add(e$id, "fit", "", "", "Q.inconsistency", x$Q.inconsistency); add(e$id, "fit", "", "", "tau2", x$tau2)
  s2_n <- s2_n + 1L; if (abs(x$Q.inconsistency - qd["Between designs", "Q"]) > 1e-10 * max(1, abs(x$Q.inconsistency))) s2_fail <- s2_fail + 1L
  for (i in keep) {
    tt <- lk[[ns$comparison[i]]]
    if (is.null(tt)) stop("cannot parse netsplit comparison ", ns$comparison[i], " in ", e$id)
    for (mode in c("common", "random")) {
      dr <- ns[[paste0("direct.", mode)]]; ir <- ns[[paste0("indirect.", mode)]]; cr <- ns[[paste0("compare.", mode)]]
      v <- c(direct = dr$TE[i], direct_se = dr$seTE[i], indirect = ir$TE[i], indirect_se = ir$seTE[i],
             difference = cr$TE[i], z_statistic = cr$statistic[i], p_value = cr$p[i])
      for (o in 1:2) {
        a <- if (o == 1) tt[1] else tt[2]; b <- if (o == 1) tt[2] else tt[1]; sg <- if (o == 1) 1 else -1
        vv <- v; vv[c("direct","indirect","difference","z_statistic")] <- sg * vv[c("direct","indirect","difference","z_statistic")]
        for (q in names(vv)) add(e$id, paste0("split_", mode), a, b, q, vv[[q]])
      }
    }
    # orientation self-check (S2b): netsplit "a:b" direct == TE.direct.common[a, b]
    s2_n <- s2_n + 1L
    if (abs(ns$direct.common$TE[i] - x$TE.direct.common[tt[1], tt[2]]) > 1e-10 * max(1, abs(x$TE.direct.common[tt[1], tt[2]]))) s2_fail <- s2_fail + 1L
    # network estimate (for planted defect M4)
    for (o in 1:2) { a <- if (o == 1) tt[1] else tt[2]; b <- if (o == 1) tt[2] else tt[1]
      add(e$id, "nma_common", a, b, "TE", x$TE.common[a, b]); add(e$id, "nma_common", a, b, "seTE", x$seTE.common[a, b]) }
  }
}
ref <- data.frame(acc$m[seq_len(acc$n), , drop = FALSE], stringsAsFactors = FALSE)
names(ref) <- c("network", "item", "t1", "t2", "quantity"); ref$value <- sprintf("%.17g", acc$v[seq_len(acc$n)])
write.csv(ref, file.path(outdir, paste0("ref_N_", ver, ".csv")), row.names = FALSE)
writeLines(jsonlite::toJSON(incl, auto_unbox = TRUE, pretty = TRUE, digits = NA), file.path(outdir, paste0("inclusion_", ver, ".json")))

# ---- Reference U (base R) on two-arm grid networks; S1 ----
refU <- function(dat) {
  trts <- sort(unique(c(dat$treat1, dat$treat2))); p <- length(trts) - 1
  X <- matrix(0, nrow(dat), p, dimnames = list(NULL, trts[-1]))
  for (i in seq_len(nrow(dat))) { if (dat$treat1[i] != trts[1]) X[i, dat$treat1[i]] <- 1; if (dat$treat2[i] != trts[1]) X[i, dat$treat2[i]] <- -1 }
  W <- diag(1 / dat$seTE^2); V <- solve(t(X) %*% W %*% X); b <- V %*% t(X) %*% W %*% dat$TE
  res <- dat$TE - X %*% b; Qt <- sum(res^2 / dat$seTE^2)
  des <- paste(pmin(dat$treat1, dat$treat2), pmax(dat$treat1, dat$treat2))
  Qw <- 0; for (d in unique(des)) { j <- des == d; s <- ifelse(dat$treat1[j] < dat$treat2[j], 1, -1)
    y <- s * dat$TE[j]; w <- 1 / dat$seTE[j]^2; m <- sum(w * y) / sum(w); Qw <- Qw + sum(w * (y - m)^2) }
  dfb <- length(unique(des)) - p; Qb <- Qt - Qw
  out <- list(Q_between = Qb, df_between = dfb, p_between = pchisq(Qb, dfb, lower.tail = FALSE), split = list())
  bb <- c(0, b); names(bb) <- trts; VV <- matrix(0, p + 1, p + 1, dimnames = list(trts, trts)); VV[-1, -1] <- V
  for (d in unique(des)) {
    tt <- strsplit(d, " ")[[1]]; a <- tt[1]; c2 <- tt[2]; j <- des == d
    s <- ifelse(dat$treat1[j] == a, 1, -1); y <- s * dat$TE[j]; w <- 1 / dat$seTE[j]^2
    dir <- sum(w * y) / sum(w); vdir <- 1 / sum(w)
    nma <- bb[[a]] - bb[[c2]]; vnma <- VV[a, a] + VV[c2, c2] - 2 * VV[a, c2]
    if (vnma >= vdir * (1 - 1e-12)) next  # no indirect evidence
    prop <- vnma / vdir; ind <- (nma - prop * dir) / (1 - prop); vind <- 1 / (1 / vnma - 1 / vdir)
    z <- (dir - ind) / sqrt(vdir + vind)
    out$split[[paste(a, c2)]] <- c(direct = dir, direct_se = sqrt(vdir), indirect = ind, indirect_se = sqrt(vind),
                                   difference = dir - ind, z_statistic = z, p_value = 2 * pnorm(-abs(z)))
  }
  out
}
s1_n <- 0L; s1_fail <- 0L; s1_max <- 0; tolS1 <- function(a, b) abs(a - b) <= 1e-10 + 1e-10 * abs(b)
refN <- ref; refN$value <- as.numeric(refN$value)
refNidx <- setNames(refN$value, paste(refN$network, refN$item, refN$t1, refN$t2, refN$quantity, sep = ""))
getN <- function(net, item, t1, t2, q) unname(refNidx[paste(net, item, t1, t2, q, sep = "")])
for (e in man) {
  if (e$kind != "C" || e$multiarm != "none" || !isTRUE(incl[[e$id]]$included)) next
  fx <- read_fixture(file.path(P70_ROOT, "fixtures", paste0(e$id, ".csv")))
  u <- refU(fx[fx$kind == "contrast", ])
  cmp <- list(c(u$Q_between, getN(e$id, "Qdecomp", "", "", "Q_between")), c(u$df_between, getN(e$id, "Qdecomp", "", "", "df_between")),
              c(u$p_between, getN(e$id, "Qdecomp", "", "", "p_between")))
  nsplitN <- sum(refN$network == e$id & refN$item == "split_common" & refN$quantity == "direct") / 2
  if (length(u$split) != nsplitN) { s1_fail <- s1_fail + 1L; cat("S1 split count differs", e$id, length(u$split), nsplitN, "\n") }
  for (k in names(u$split)) { tt <- strsplit(k, " ")[[1]]
    for (q in names(u$split[[k]])) cmp[[length(cmp) + 1]] <- c(u$split[[k]][[q]], getN(e$id, "split_common", tt[1], tt[2], q)) }
  for (c2 in cmp) { s1_n <- s1_n + 1L
    if (length(c2) != 2 || !tolS1(c2[1], c2[2])) { s1_fail <- s1_fail + 1L } else s1_max <- max(s1_max, abs(c2[1] - c2[2]) / max(1, abs(c2[2]))) }
}
inc <- Filter(function(z) isTRUE(z$included), incl)
den <- list(netmeta = nmv, networks_included = length(inc), networks_C = sum(sapply(inc, `[[`, "kind") == "C"),
            networks_R = sum(sapply(inc, `[[`, "kind") == "R"),
            excluded = lapply(Filter(function(z) !isTRUE(z$included), incl), `[[`, "reason"),
            A1 = 3L * length(inc), A2 = 7L * sum(sapply(inc, `[[`, "n_split")), A3 = length(inc),
            split_comparisons = sum(sapply(inc, `[[`, "n_split")))
den$total <- den$A1 + den$A2 + den$A3
writeLines(jsonlite::toJSON(den, auto_unbox = TRUE, pretty = TRUE, digits = NA), file.path(outdir, paste0("denominators_", ver, ".json")))
sc <- c(sprintf("netmeta %s", nmv),
        sprintf("S1 N vs U (two-arm grid networks): %d comparisons, %d fail, largest scaled difference %.3g", s1_n, s1_fail, s1_max),
        sprintf("S2 Q.inconsistency == decomp.design between designs, netsplit orientation == TE.direct.common: %d checks, %d fail", s2_n, s2_fail))
writeLines(sc, file.path(outdir, paste0("selfcheck_", ver, ".txt"))); cat(sc, sep = "\n")
cat("networks included", den$networks_included, "(C", den$networks_C, "R", den$networks_R, "); checks A1", den$A1, "A2", den$A2, "A3", den$A3, "total", den$total, "\n")
if (length(den$excluded)) print(den$excluded)
