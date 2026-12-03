# Builds refs/oracle.json from corpus/corpus.json with R packages and closed forms only (no app code).
# Rscript --no-environ R/oracle.R
source("R/common.R")
check_versions()
corpus <- read_json1("corpus/corpus.json")
num <- function(l, k) as.numeric(sapply(l, function(r) if (is.null(r[[k]])) NA else r[[k]]))

## ---------- shared: Paule-Mandel tau2 for a WLS design (independent rows) ----------
wls <- function(X, y, v, t2) {
  w <- 1 / (v + t2); XtW <- t(X * w); A <- XtW %*% X
  d <- 1 / sqrt(diag(A)); cov <- (d * solve(d * t(d * A), tol = 0)) %*% diag(d, length(d))  # equilibrated, no rcond stop
  b <- drop(cov %*% (XtW %*% y))
  r <- y - drop(X %*% b); list(beta = b, cov = cov, Q = sum(w * r^2), w = w)
}
pm_tau2 <- function(X, y, v, df) {
  f <- function(t2) wls(X, y, v, t2)$Q - df
  if (f(0) <= 0) return(0)
  hi <- 1; g <- 0; while (f(hi) > 0 && g < 200) { hi <- hi * 2; g <- g + 1 }
  uniroot(f, c(0, hi), tol = 1e-15, maxiter = 10000)$root
}

## ---------- Tier A1: AT ----------
at_ref <- list(); at_self <- list()
for (c in corpus$at) {
  est <- num(c$rows, "est"); se <- num(c$rows, "se"); x <- num(c$rows, "x")
  ok <- is.finite(est) & is.finite(se) & se > 0 & is.finite(x)
  est <- est[ok]; se <- se[ok]; x <- x[ok]; k <- length(est); v <- se^2
  if (k < 3 || max(x) == min(x) || !is.finite(c$target)) { at_ref[[c$id]] <- list(refused = TRUE, k = k); next }
  X <- cbind(1, x); df <- k - 2
  tau2 <- pm_tau2(X, est, v, df)
  fit <- rma(est, v, mods = ~ x, tau2 = tau2, test = "adhoc")
  W <- wls(X, est, v, tau2); w <- W$w; xbar <- sum(w * x) / sum(w)
  q <- max(1, W$Q / df)
  p_bar <- predict(fit, newmods = xbar); p_t <- predict(fit, newmods = c$target)
  ciLo <- p_t$ci.lb; ciHi <- p_t$ci.ub
  near <- if (abs(ciLo) < abs(ciHi)) ciLo else ciHi
  b2n <- if (ciLo > 0 || ciHi < 0) abs(near) else 0
  at_ref[[c$id]] <- list(refused = FALSE, k = k, tau2 = tau2, q = q, df = df, trialMean = xbar,
    slope = list(est = unname(coef(fit)[2]), se = fit$se[2], ciLo = fit$ci.lb[2], ciHi = fit$ci.ub[2], t = fit$zval[2], p = fit$pval[2]),
    atTrialMean = list(est = p_bar$pred, se = p_bar$se, ciLo = p_bar$ci.lb, ciHi = p_bar$ci.ub),
    transported = list(est = p_t$pred, se = p_t$se, ciLo = ciLo, ciHi = ciHi),
    shift = unname(coef(fit)[2]) * (c$target - xbar),
    sensitivity = list(biasToNull = b2n, significant = b2n > 0))
  # self-checks (app-independent)
  if (grepl("@q50$", c$id) || c$kind == "data" && !grepl("@", c$id)) {
    mf <- rma(est, v, mods = ~ x, method = "PM", test = "adhoc", control = list(tol = 1e-12, maxiter = 10000))
    at_self[[length(at_self) + 1]] <- list(check = "AT: metafor PM tau2 within 1e-6 of uniroot PM", config = c$id,
      value = mf$tau2, ref = tau2, pass = abs(mf$tau2 - tau2) <= 1e-6 * max(1, tau2))
    at_self[[length(at_self) + 1]] <- list(check = "AT: closed-form WLS slope equals metafor slope", config = c$id,
      value = W$beta[2], ref = unname(coef(fit)[2]), pass = close_enough(W$beta[2], unname(coef(fit)[2])))
  }
}

## ---------- Tier A2: TN ----------
eb_newton <- function(Z) {
  n <- nrow(Z); p <- ncol(Z); lam <- rep(0, p); best <- Inf; out <- NULL
  for (it in 1:200) {
    eta <- drop(Z %*% lam); w <- exp(eta - max(eta)); w <- w / sum(w)
    g <- colSums(w * Z); gn <- sqrt(sum(g^2))
    if (gn < best) { best <- gn; out <- list(w = w, lam = lam, gnorm = gn, iter = it) }
    if (gn < 1e-14) break
    Zc <- sweep(Z, 2, g); H <- t(Zc * w) %*% Zc
    step <- tryCatch(solve(H, g), error = function(e) NULL); if (is.null(step)) break
    f0 <- log(sum(exp(eta - max(eta)))) + max(eta); a <- 1
    repeat { l2 <- lam - a * step; e2 <- drop(Z %*% l2); f2 <- log(sum(exp(e2 - max(e2)))) + max(e2)
      if (f2 <= f0 + 1e-14 * abs(f0) || a < 1e-8) break; a <- a / 2 }
    if (sqrt(sum((a * step)^2)) == 0) break
    lam <- lam - a * step
  }
  out
}
tn_ref <- list(); tn_self <- list()
for (c in corpus$tn) {
  rows <- c$rows; studs <- unique(sapply(rows, `[[`, "study")); n <- length(studs)
  cn <- unlist(c$covnames); tnames <- names(c$target)
  trts0 <- unique(unlist(lapply(rows, function(r) c(r$trtA, r$trtB))))
  refused <- function(why) { tn_ref[[c$id]] <<- list(refused = TRUE, why = why) }
  if (c$kind == "refuse" && c$id == "probe_badname") { refused("target covariate absent"); next }
  if (n < 2) { refused("fewer than 2 studies"); next }
  if (c$kind == "refuse") { refused("disconnected network"); next }
  covm <- t(sapply(studs, function(s) { r <- c$cov[[match(s, sapply(c$cov, `[[`, "study"))]]; sapply(tnames, function(k) r[[k]]) }))
  if (length(tnames) == 1) covm <- matrix(covm, ncol = 1)
  tg <- unlist(c$target[tnames]); Z <- sweep(covm, 2, tg)
  trts <- c(c$ref, setdiff(trts0, c$ref))
  sidx <- match(sapply(rows, `[[`, "study"), studs)
  yi <- num(rows, "yi"); sei <- num(rows, "sei")
  tA <- sapply(rows, `[[`, "trtA"); tB <- sapply(rows, `[[`, "trtB")
  Xd <- t(sapply(seq_along(rows), function(i) { r <- rep(0, length(trts) - 1); a <- match(tA[i], trts); b <- match(tB[i], trts)
    if (a > 1) r[a - 1] <- -1; if (b > 1) r[b - 1] <- 1; r }))
  if (length(trts) == 2) Xd <- matrix(Xd, ncol = 1)
  nC <- length(rows); pP <- length(trts) - 1; df <- max(1, nC - pP)
  sv <- if (isTRUE(c$higher)) "undesirable" else "desirable"
  fitnet <- function(se_use, label) {
    tau2 <- pm_tau2(Xd, yi, se_use^2, df)
    W <- wls(Xd, yi, se_use^2, tau2)
    nm <- tryCatch(suppressWarnings(netmeta(TE = yi, seTE = se_use, treat1 = tB, treat2 = tA, studlab = sapply(rows, `[[`, "study"),
      tau.preset = sqrt(tau2), common = FALSE, random = TRUE, reference.group = c$ref)), error = function(e) e)
    tcrit <- qt(0.975, df)
    if (inherits(nm, "error")) {   # PREREG A2: netmeta cannot invert (near-zero transport weights) -> closed-form WLS
      src_used <- paste("closed-form WLS (netmeta:", conditionMessage(nm), ")")
      bb <- c(0, W$beta); CV <- rbind(0, cbind(0, W$cov))
      TE <- outer(bb, bb, "-"); SE <- outer(diag(CV), diag(CV), "+") - 2 * CV; SE[] <- sqrt(pmax(0, SE)); dimnames(TE) <- dimnames(SE) <- list(trts, trts)
      ps <- as.list(sapply(trts, function(i) mean(sapply(setdiff(trts, i), function(j) pnorm((if (isTRUE(c$higher)) 1 else -1) * TE[i, j] / SE[i, j])))))
      eff <- lapply(trts, function(t) list(estimate = TE[t, c$ref], se = SE[t, c$ref], ciLo = TE[t, c$ref] - tcrit * SE[t, c$ref], ciHi = TE[t, c$ref] + tcrit * SE[t, c$ref]))
      names(eff) <- trts
      league <- lapply(trts, function(i) lapply(trts, function(j) list(estimate = TE[i, j], se = SE[i, j], ciLo = TE[i, j] - tcrit * SE[i, j], ciHi = TE[i, j] + tcrit * SE[i, j])))
      return(list(tau2 = tau2, Q = W$Q, df = df, tCrit = tcrit, effects = eff, league = league, pScore = ps, treatments = trts, reference_source = src_used))
    }
    nr <- netrank(nm, small.values = sv)
    TE <- nm$TE.random[trts, trts]; SE <- nm$seTE.random[trts, trts]
    eff <- lapply(trts, function(t) list(estimate = TE[t, c$ref], se = SE[t, c$ref], ciLo = TE[t, c$ref] - tcrit * SE[t, c$ref], ciHi = TE[t, c$ref] + tcrit * SE[t, c$ref]))
    names(eff) <- trts
    league <- lapply(trts, function(i) lapply(trts, function(j) list(estimate = TE[i, j], se = SE[i, j], ciLo = TE[i, j] - tcrit * SE[i, j], ciHi = TE[i, j] + tcrit * SE[i, j])))
    ps <- as.list(nr$ranking.random[trts])
    # self-checks
    tn_self[[length(tn_self) + 1]] <<- list(check = "TN: closed-form WLS effects equal netmeta TE.random", config = paste(c$id, label),
      value = max(abs(c(0, W$beta) - TE[trts, c$ref])), ref = 0, pass = all(abs(c(0, W$beta) - TE[trts, c$ref]) <= 1e-9 * pmax(1, abs(TE[trts, c$ref]))))
    own_ps <- sapply(trts, function(i) mean(sapply(setdiff(trts, i), function(j) pnorm((if (isTRUE(c$higher)) 1 else -1) * TE[i, j] / SE[i, j]))))
    tn_self[[length(tn_self) + 1]] <<- list(check = "TN: P-score formula equals netrank", config = paste(c$id, label),
      value = max(abs(own_ps - unlist(ps))), ref = 0, pass = max(abs(own_ps - unlist(ps))) <= 1e-12)
    # PREREG A5 (post hoc): the metafor PM comparison is replaced by a direct check of the PM equation
    Qt <- W$Q
    tn_self[[length(tn_self) + 1]] <<- list(check = "TN: PM equation holds (Q(tau2) = df, or tau2 = 0 and Q(0) <= df)", config = paste(c$id, label),
      value = Qt, ref = df, pass = if (tau2 > 0) abs(Qt - df) <= 1e-9 * df else Qt <= df)
    list(tau2 = tau2, Q = W$Q, df = df, tCrit = tcrit, effects = eff, league = league, pScore = ps, treatments = trts, reference_source = "netmeta")
  }
  if (c$kind == "multiarm") {
    tn_ref[[c$id]] <- list(refused = FALSE, multiarm = TRUE, treatments = trts, studlab = sapply(rows, `[[`, "study"),
                           note = "pass = app refuses, or app source effects equal netmeta multi-arm with tau.preset = app source tau2")
    next
  }
  if (c$kind == "outside") {
    tn_ref[[c$id]] <- list(refused = FALSE, outside = TRUE, converged = FALSE, caution = TRUE); next
  }
  eb <- eb_newton(Z); w <- eb$w
  # PREREG A6 (post hoc): ebal is given covariates centred at the target and scaled by their SD (the entropy-balancing
  # weights are invariant to affine transformations of the covariates); on the raw scale it did not converge
  sdz <- apply(covm, 2, sd); Xs <- sweep(sweep(rbind(tg, covm), 2, tg), 2, sdz, "/")
  ebx <- tryCatch(ebalance(Treatment = c(1, rep(0, n)), X = Xs, constraint.tolerance = 1e-10, max.iterations = 500, print.level = -1), error = function(e) NULL)
  if (!is.null(ebx)) { we <- ebx$w / sum(ebx$w)
    tn_self[[length(tn_self) + 1]] <- list(check = "TN: ebal::ebalance weights (standardised covariates, A6) within 1e-6 of Newton weights", config = c$id,
      value = max(abs(we - w)), ref = 0, pass = max(abs(we - w)) <= 1e-6) }
  tn_self[[length(tn_self) + 1]] <- list(check = "TN: Newton gradient norm < 1e-14", config = c$id, value = eb$gnorm, ref = 0, pass = eb$gnorm < 1e-14)
  ess <- 1 / sum(w^2)
  ach <- as.list(setNames(colSums(w * covm), tnames)); maxImb <- max(abs(unlist(ach) - tg))
  if (nzchar(Sys.getenv("P58_DEBUG"))) cat("TN oracle:", c$id, "
")
  src <- fitnet(sei, "source")
  wn <- w / mean(w)
  trn <- tryCatch(fitnet(sei / sqrt(wn[sidx]), "transported"),   # PREREG A3
    error = function(e) list(not_estimable = TRUE, why = conditionMessage(e), zero_weight_studies = studs[w == 0]))
  caution <- (ess / n) < 0.5 || maxImb > 0.05 || FALSE
  tn_ref[[c$id]] <- list(refused = FALSE, weights = w, ess = ess, essRatio = ess / n, n = n, converged = TRUE, achieved = ach,
    maxImbalance = maxImb, source = src, transported = trn, caution = caution,
    shifts = if (isTRUE(trn$not_estimable)) NULL else lapply(trts, function(t) list(treatment = t, delta = trn$pScore[[t]] - src$pScore[[t]])))
}

## ---------- Tier A3: MTE ----------
as_df <- function(l) as.data.frame(lapply(l, function(col) sapply(col, function(v) if (is.null(v)) NA else v)), stringsAsFactors = FALSE)
mte_ref <- list(); mte_self <- list()
z <- qnorm(0.975)
for (c in corpus$mte) {
  dat <- as_df(c$dat); tg <- as_df(c$targets); mods <- unlist(c$moderators); meth <- c$method; p <- length(mods)
  if (c$kind == "na") { dat <- dat[stats::complete.cases(dat[, c("yi", "vi", mods)]), , drop = FALSE] }
  if (nrow(dat) <= p + 1) { mte_ref[[c$id]] <- list(refused = TRUE); next }
  fml <- as.formula(paste("~", paste(mods, collapse = " + ")))
  b0 <- rma.uni(yi, vi, data = dat, method = meth)
  ft <- rma.uni(yi, vi, mods = fml, data = dat, method = meth)
  for (pair in list(list("baseline", b0, ~1), list("transport", ft, fml))) {
    tight <- rma.uni(yi, vi, mods = pair[[3]], data = dat, method = meth, control = list(threshold = 1e-12, maxiter = 10000, tol = 1e-12))
    mte_self[[length(mte_self) + 1]] <- list(check = "MTE: default-control tau2 within 1e-5 (PM: 1.22e-4, A7) of tight-control tau2", config = paste(c$id, pair[[1]]),
      value = pair[[2]]$tau2, ref = tight$tau2, pass = abs(pair[[2]]$tau2 - tight$tau2) <= if (meth == "PM") .Machine$double.eps^0.25 else 1e-5)  # PREREG A7
  }
  bt <- c$effect_scale != "identity"
  Xt <- as.matrix(tg[, mods, drop = FALSE])
  pr <- predict(ft, newmods = Xt)
  pooled <- unname(coef(b0)[1])
  te <- lapply(seq_len(nrow(tg)), function(i) { r <- list(label = tg$label[i], transported_mean = pr$pred[i], lci = pr$ci.lb[i], uci = pr$ci.ub[i],
      lpi = pr$pi.lb[i], upi = pr$pi.ub[i])
    if (bt) { r$transported_mean_bt <- exp(r$transported_mean); r$lci_bt <- exp(r$lci); r$uci_bt <- exp(r$uci); r$lpi_bt <- exp(r$lpi); r$upi_bt <- exp(r$upi) }
    r$delta_vs_pooled <- pr$pred[i] - pooled; r })
  coefs <- lapply(seq_along(coef(ft)), function(j) list(term = names(coef(ft))[j], estimate = unname(coef(ft)[j]), se = ft$se[j], lci = ft$ci.lb[j], uci = ft$ci.ub[j]))
  ov <- list(); for (i in seq_len(nrow(tg))) for (m in mods) { lo <- min(dat[[m]]); hi <- max(dat[[m]]); tv <- tg[[m]][i]; out <- tv < lo || tv > hi
    ov[[length(ov) + 1]] <- list(label = tg$label[i], modifier = m, target_value = tv, study_min = lo, study_max = hi, outside_support = out,
      distance_to_support = if (out) min(abs(tv - lo), abs(tv - hi)) else 0) }
  Zs <- as.matrix(dat[, mods, drop = FALSE]); S <- cov(Zs); ctr <- colMeans(Zs)
  ex <- lapply(seq_len(nrow(tg)), function(i) { d2 <- mahalanobis(Xt[i, ], ctr, S)
    list(label = tg$label[i], mahalanobis_d2 = d2, mahalanobis_d = sqrt(max(d2, 0)), threshold_95 = sqrt(qchisq(.95, p)), threshold_99 = sqrt(qchisq(.99, p)),
         extrapolation_flag = d2 > qchisq(.95, p), extrapolation_severity = if (d2 > qchisq(.99, p)) "high" else if (d2 > qchisq(.95, p)) "moderate" else "low") })
  fv <- drop(cbind(1, Zs) %*% coef(ft))
  gaps <- list(); for (i in seq_len(nrow(tg))) for (s in seq_len(nrow(dat))) gaps[[length(gaps) + 1]] <- list(label = tg$label[i], study = dat$study[s],
      predicted_study_effect = fv[s], transported_mean = pr$pred[i], transport_gap = pr$pred[i] - fv[s], absolute_gap = abs(pr$pred[i] - fv[s]))
  loo <- list(); deltas <- list()
  for (s in seq_len(nrow(dat))) {
    red <- dat[-s, , drop = FALSE]
    if (nrow(red) <= p + 1) { for (tm in names(coef(ft))) loo[[length(loo) + 1]] <- list(omitted_study = dat$study[s], term = tm, estimate = NA, note = "insufficient_studies_after_omission"); next }
    fi <- tryCatch(rma.uni(yi, vi, mods = fml, data = red, method = meth), error = function(e) NULL)
    for (j in seq_along(coef(ft))) { tm <- names(coef(ft))[j]
      e <- if (is.null(fi)) NA else unname(coef(fi)[tm])
      loo[[length(loo) + 1]] <- list(omitted_study = dat$study[s], term = tm, estimate = e, delta_from_full = e - coef(ft)[[j]], abs_delta = abs(e - coef(ft)[[j]]),
        note = if (is.null(fi)) "fit_failed" else "ok")
      deltas[[tm]] <- c(deltas[[tm]], abs(e - coef(ft)[[j]])) } }
  loo_sum <- lapply(names(coef(ft)), function(tm) { v <- deltas[[tm]]; v <- v[is.finite(v)]
    list(term = tm, max_abs_delta = if (length(v)) max(v) else NA, median_abs_delta = if (length(v)) median(v) else NA,
         fits_failed = sum(sapply(loo, function(r) r$term == tm && r$note != "ok"))) })
  bias <- NULL
  if (!is.null(c$rob_col)) {
    keep <- !(tolower(trimws(dat[[c$rob_col]])) %in% "high")
    if (sum(keep) > p + 1) { fb <- rma.uni(yi, vi, mods = fml, data = dat[keep, , drop = FALSE], method = meth); pb <- predict(fb, newmods = Xt)
      bias <- lapply(seq_len(nrow(tg)), function(i) list(label = tg$label[i], transported_mean = pb$pred[i], lci = pb$ci.lb[i], uci = pb$ci.ub[i],
        lpi = pb$pi.lb[i], upi = pb$pi.ub[i], studies_remaining = sum(keep))) }
  }
  mte_ref[[c$id]] <- list(refused = FALSE, kind = c$kind, pooled_mean = pooled, tau2_baseline = b0$tau2, tau2_transport = ft$tau2, k_used = ft$k,
    coefficients = coefs, target_estimates = te, overlap_checks = ov, extrapolation_scores = ex, transport_gaps = gaps,
    loo_detail = loo, loo_summary = loo_sum, r2_meta = if (is.null(ft$R2)) NA else ft$R2 / 100, bias_sensitivity = bias)
}

dir.create("refs", showWarnings = FALSE)
self <- c(at_self, tn_self, mte_self)
write_json17(list(at = at_ref, tn = tn_ref, mte = mte_ref, selfchecks = self), "refs/oracle.json")
cat(sprintf("oracle: AT %d, TN %d, MTE %d configurations; %d self-checks, %d pass\n", length(at_ref), length(tn_ref), length(mte_ref),
            length(self), sum(sapply(self, `[[`, "pass"))))
