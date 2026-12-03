# Oracles O1-O5 and scoring of one capture against them.  Sourced by validate.R.
suppressPackageStartupMessages({ library(jsonlite); library(metafor); library(netmeta) })

ds_df <- function(corpus, nm) {   # the exact values the page received (the CSV text, 17 significant digits) (A5)
  read.csv(text = corpus$datasets[[nm]]$csv, colClasses = c("character", "character", "numeric", "numeric", "numeric"))
}

# ---------- page rules re-implemented in R (documented rules, used to build the R reference) ----------
arm_weights <- function(d, multiArm) {
  w <- 1 / d$se^2
  if (multiArm) { na <- tapply(d$treatment, d$study, function(x) length(unique(x))); w <- w / as.numeric(na[d$study]) }
  w
}
shift_of <- function(dose) { mp <- suppressWarnings(min(dose[dose > 0])); if (is.finite(mp)) mp * 0.5 else max(1, max(dose) * 0.1) }
knots_of <- function(dose) {
  s <- sort(dose); u <- unique(s); if (length(u) < 3) return(numeric(0))
  k <- min(4, length(u)); pr <- if (k == 3) c(.1, .5, .9) else c(.05, .35, .65, .95)
  sort(unique(s[floor(pr * (length(s) - 1)) + 1]))
}
rcs_basis <- function(d, kn, icpt) {
  K <- length(kn); last <- kn[K]; lm1 <- kn[K - 1]; den <- if (last - lm1 == 0) 1 else last - lm1
  cols <- list(); if (icpt) cols[["c0"]] <- rep(1, length(d)); cols[["lin"]] <- d
  for (j in 1:(K - 2)) {                     # Harrell: one term per knot except the last two
    kj <- kn[j]
    cols[[paste0("s", j)]] <- pmax(d - kj, 0)^3 - pmax(d - lm1, 0)^3 * ((last - kj) / den) + pmax(d - last, 0)^3 * ((lm1 - kj) / den)
  }
  do.call(cbind, cols)
}
fp_term <- function(x, p) if (p == 0) log(x) else x^p
fp_basis <- function(d, shift, powers, icpt) {
  x <- d + shift; t1 <- fp_term(x, powers[1]); cols <- list(); if (icpt) cols$c0 <- rep(1, length(d)); cols$t1 <- t1
  if (length(powers) > 1) cols$t2 <- if (powers[2] == powers[1]) t1 * log(x) else fp_term(x, powers[2])
  do.call(cbind, cols)
}
ll_basis <- function(d, shift, icpt) if (icpt) cbind(1, log(d + shift)) else cbind(log(d + shift))
fullrank <- function(X, w) { X <- as.matrix(X); if (!all(is.finite(X))) return(FALSE); qr(X * sqrt(w))$rank == ncol(X) }

# basis function for treatment t under model m (needs the page's FP powers)
basis_fun <- function(m, dt, fb, fit) {
  if (m == "log_linear") { sh <- shift_of(dt); return(function(d) ll_basis(d, sh, fb)) }
  if (m == "rcs") { kn <- knots_of(dt); return(function(d) rcs_basis(d, kn, fb)) }
  if (m == "fp") { sh <- shift_of(dt); pw <- unlist(fit$powers); return(function(d) fp_basis(d, sh, pw, fb)) }
  stop("not a linear model")
}

r_fitted_set <- function(m, d, w, fb) {
  out <- character(0)
  for (t in unique(d$treatment)) {
    i <- d$treatment == t; if (sum(i) < 2) next
    dt <- d$dose[i]; wt <- w[i]
    ok <- switch(m,
      log_linear = TRUE,
      rcs = { kn <- knots_of(dt); length(kn) >= 3 && fullrank(rcs_basis(dt, kn, fb), wt) },
      fp = { sh <- shift_of(dt); P <- c(-2, -1, -0.5, 0, 0.5, 1, 2, 3)
             any(sapply(P, function(p) fullrank(fp_basis(dt, sh, p, fb), wt))) ||
             any(unlist(lapply(P, function(p1) sapply(P[P >= p1], function(p2) fullrank(fp_basis(dt, sh, c(p1, p2), fb), wt))))) })
    if (isTRUE(ok)) out <- c(out, t)
  }
  out
}

# ---------- O1: joint weighted least squares ----------
o1_joint <- function(m, d, w, fb, fits, set, target, ref) {
  if (!length(set)) return(list(rows = d[0, ], fitted = numeric(0), targets = list(), refFitted = FALSE))
  keep <- d$treatment %in% set
  dd <- d[keep, ]; ww <- w[keep]
  studies <- unique(dd$study)
  S <- outer(dd$study, studies, `==`) * 1
  bf <- list(); blocks <- list(); cn <- list()
  for (t in set) {
    bf[[t]] <- basis_fun(m, dd$dose[dd$treatment == t], fb, fits[[t]])
    B <- matrix(0, nrow(dd), ncol(bf[[t]](1))); it <- dd$treatment == t
    B[it, ] <- bf[[t]](dd$dose[it]); blocks[[t]] <- B
  }
  X <- cbind(S, do.call(cbind, blocks))
  fit <- lm.wfit(X, dd$effect, ww)
  beta <- fit$coefficients; beta[is.na(beta)] <- 0
  # target contrasts and their estimability
  ns <- length(studies); off <- ns; pos <- list()
  for (t in set) { k <- ncol(blocks[[t]]); pos[[t]] <- off + seq_len(k); off <- off + k }
  Xs <- X * sqrt(ww); Q <- qr(t(Xs))
  tg <- list()
  refFitted <- ref %in% set
  for (t in set) {
    cvec <- numeric(ncol(X)); cvec[pos[[t]]] <- bf[[t]](target)
    if (refFitted) cvec[pos[[ref]]] <- cvec[pos[[ref]]] - bf[[ref]](target)
    proj <- qr.fitted(Q, cvec); est <- sqrt(sum((cvec - proj)^2)) <= 1e-8 * max(1, sqrt(sum(cvec^2)))
    tg[[t]] <- list(value = sum(cvec * beta), estimable = est)
  }
  list(rows = dd, fitted = fit$fitted.values, targets = tg, refFitted = refFitted)
}

# ---------- O3: residual heterogeneity ----------
tau2_p0 <- function(y, v, method) {   # no fixed effects (rank-0 design): R closed forms
  k <- length(y)
  Qat <- function(t2) sum(y^2 / (v + t2))
  root <- function(target) { if (Qat(0) <= target) return(0); hi <- 1; while (Qat(hi) > target) hi <- hi * 2
    uniroot(function(t2) Qat(t2) - target, c(0, hi), tol = 1e-15)$root }
  switch(method,
    DL = max(0, (sum(y^2 / v) - k) / sum(1 / v)),
    SJ = { t0 <- var(y) * (k - 1) / k; max(0, t0 * sum(y^2 / (v + t0)) / k) },
    PM = root(k), EB = root(k),
    REML = { g <- function(t2) sum((y^2 - v - t2) / (v + t2)^2)   # ML = REML when there are no fixed effects
             if (g(0) <= 0) 0 else { hi <- 1; while (g(hi) > 0) hi <- hi * 2; uniroot(g, c(0, hi), tol = 1e-15)$root } })
}
# Textbook generalised estimators with a numerically stable (QR) projection; used where metafor centres yi (A6)
tau2_qr <- function(y, v, X, method) {
  k <- length(y); p <- ncol(X)
  Pof <- function(t2) { sw <- sqrt(1 / (v + t2)); Q <- qr.Q(qr(X * sw)); (diag(k) - Q %*% t(Q)) * outer(sw, sw) }
  rss <- function(t2) c(t(y) %*% Pof(t2) %*% y)
  root <- function() { if (rss(0) <= k - p) return(0); hi <- 1; while (rss(hi) > k - p) hi <- hi * 2
    uniroot(function(t2) rss(t2) - (k - p), c(0, hi), tol = 1e-15)$root }
  switch(method,
    DL = { P <- Pof(0); max(0, (c(t(y) %*% P %*% y) - (k - p)) / sum(diag(P))) },
    SJ = { t0 <- var(y) * (k - 1) / k; if (t0 <= 0) 0 else max(0, t0 * rss(t0) / (k - p)) },
    PM = root(), EB = root(),
    REML = { sc <- function(t2) { P <- Pof(t2); Py <- P %*% y; sum(Py^2) - sum(diag(P)) }
             if (sc(0) <= 0) 0 else { hi <- 1; while (sc(hi) > 0) hi <- hi * 2; uniroot(sc, c(0, hi), tol = 1e-15)$root } })
}
o3_tau2 <- function(y, v, X, method) {
  X <- as.matrix(X); X <- X[, colSums(abs(X)) > 0, drop = FALSE]
  p <- if (ncol(X)) qr(X)$rank else 0
  if (p > 0 && p < ncol(X)) { q <- qr(X); X <- X[, sort(q$pivot[seq_len(p)]), drop = FALSE] }   # independent columns (A5)
  if (p == 0) return(list(value = tau2_p0(y, v, method), src = "R closed form (p=0)"))
  if (length(y) <= p) return(list(value = 0, src = "k<=p"))
  has_const <- qr(cbind(X, 1))$rank == p           # a constant lies in the column space: metafor's centring is immaterial
  if (!has_const && !isTRUE(getOption("p61.prereg.metafor"))) return(list(value = tau2_qr(y, v, X, method), src = paste("R QR closed form", method, "(no constant column; A6)")))
  r <- tryCatch(rma(yi = y, vi = v, mods = X, intercept = FALSE, method = method,
                    control = list(threshold = 1e-12, maxiter = 10000, tol = 1e-15)), error = function(e) e)
  if (inherits(r, "error")) {
    if (isTRUE(getOption("p61.prereg.metafor"))) return(list(value = NA_real_, src = paste("metafor error:", conditionMessage(r))))
    return(list(value = tau2_qr(y, v, X, method), src = paste("R QR closed form after metafor error:", conditionMessage(r))))   # A8
  }
  list(value = r$tau2, src = paste("metafor", method))
}

# ---------- O4: weighted SSE minimum over the page's search region ----------
O4_CACHE <- new.env()
o4_min <- function(pts, model, fb) {   # memoised: the same points give the same reference (speed only)
  key <- paste(model, fb, paste(sprintf('%.17g', unlist(pts)), collapse = ','))
  if (!is.null(O4_CACHE[[key]])) return(O4_CACHE[[key]])
  v <- o4_min_raw(pts, model, fb); assign(key, v, envir = O4_CACHE); v
}
o4_min_raw <- function(pts, model, fb) {
  d <- pts$dose; y <- pts$value; w <- pts$weight
  mp <- suppressWarnings(min(d[d > 0])); D <- max(d); safe <- if (is.finite(mp)) mp else max(D, 1)
  R <- max(y) - min(y); if (R == 0) R <- 1
  # all doses 0: both curves are constant (e0, or 0 without free baseline); closed form (A4)
  if (D == 0) return(if (fb) sum(w * (y - sum(w * y) / sum(w))^2) else sum(w * y^2))
  set.seed(61)
  if (model == "emax") {
    f <- function(p) { e0 <- if (fb) p[3] else 0; sum(w * (e0 + p[1] * d / (p[2] + d) - y)^2) }
    lo <- c(-2 * R, safe * 0.01); hi <- c(3 * R, D * 5)
    if (fb) { lo <- c(lo, min(y) - R); hi <- c(hi, max(y) + R) }
  } else {
    logMin <- log10(max(safe * 0.2, 0.001)); logMax <- log10(max(D * 2, safe * 0.6))
    f <- function(p) { e0 <- if (fb) p[4] else 0; pw <- d^p[3]; den <- p[2]^p[3] + pw
      pred <- ifelse(den != 0, e0 + p[1] * pw / den, e0); sum(w * (pred - y)^2) }
    lo <- c(-10 * R - abs(max(y)) - abs(min(y)), 10^logMin, 0.4); hi <- c(10 * R + abs(max(y)) + abs(min(y)), 10^logMax, 5.5)
    if (fb) { lo <- c(lo, min(y) - 10 * R); hi <- c(hi, max(y) + 10 * R) }
  }
  best <- Inf
  for (s in 1:200) {
    st <- lo + runif(length(lo)) * (hi - lo)
    o <- tryCatch(optim(st, f, method = "L-BFGS-B", lower = lo, upper = hi, control = list(factr = 1e2, maxit = 2000)), error = function(e) NULL)
    if (!is.null(o) && is.finite(o$value) && o$value < best) best <- o$value
  }
  best
}

# ---------- O2: netmeta on the dose-split network ----------
o2_netmeta <- function(d) {
  cnt <- table(d$treatment); d <- d[d$treatment %in% names(cnt)[cnt >= 2], ]
  dup <- tapply(d$treatment, d$study, function(x) any(duplicated(x))); d <- d[!d$study %in% names(dup)[dup], ]
  na <- table(d$study); d <- d[d$study %in% names(na)[na >= 2], ]
  pr <- do.call(rbind, lapply(split(d, d$study), function(s) {
    cb <- combn(nrow(s), 2)
    data.frame(studlab = s$study[1], treat1 = s$treatment[cb[1, ]], treat2 = s$treatment[cb[2, ]],
               TE = s$effect[cb[1, ]] - s$effect[cb[2, ]], seTE = sqrt(s$se[cb[1, ]]^2 + s$se[cb[2, ]]^2))
  }))
  if (is.null(pr) || !nrow(pr) || !"Placebo" %in% c(pr$treat1, pr$treat2)) return(list(nodes = list(), n_studies = 0L))
  # keep the component that contains Placebo (breadth-first search over the comparison graph)
  comp <- "Placebo"
  repeat { nb <- unique(c(pr$treat2[pr$treat1 %in% comp], pr$treat1[pr$treat2 %in% comp])); nw <- union(comp, nb)
           if (length(nw) == length(comp)) break; comp <- nw }
  pr <- pr[pr$treat1 %in% comp & pr$treat2 %in% comp, ]
  nm <- netmeta(TE, seTE, treat1, treat2, studlab, data = pr, common = TRUE, random = FALSE,
                reference.group = "Placebo", sm = "MD")
  te <- nm$TE.common[, "Placebo"]; te <- te[names(te) != "Placebo"]
  list(nodes = as.list(te), n_studies = length(unique(pr$studlab)))
}

# ---------- scoring ----------
compare <- function(cap, corpus, refs_split) {
  out <- list(); add <- function(run, q, item, app, ref, tol, pass, note = "")
    out[[length(out) + 1]] <<- data.frame(run = run, quantity = q, item = item, app = as.character(app), ref = as.character(ref),
      tol = tol, pass = isTRUE(pass), note = note, stringsAsFactors = FALSE)
  numv <- function(x) if (is.null(x) || is.character(x)) NA_real_ else as.numeric(x)
  for (run in corpus$runs) {
    id <- run$id; c0 <- cap[[id]]
    if (is.null(c0)) { add(id, "capture", "run present", "missing", "present", NA, FALSE); next }
    d <- ds_df(corpus, run$dataset)
    add(id, "Q5", "identical on re-run", c0$q5_identical, TRUE, 0, isTRUE(c0$q5_identical))
    if (run$kind == "split") {
      if (run$multiArm) next   # descriptive only (PREREG)
      ref <- refs_split[[run$dataset]]
      for (nd in names(ref$nodes)) {
        a <- numv(c0$nodes[[nd]]); r <- ref$nodes[[nd]]
        add(id, "Q2", nd, a, r, TOL_EXACT, within_tol(a, r, TOL_EXACT))
      }
      next
    }
    m <- run$model; fb <- isTRUE(run$freeBaseline); w <- arm_weights(d, isTRUE(run$multiArm))
    if (m %in% c("log_linear", "rcs", "fp")) {
      set <- r_fitted_set(m, d, w, fb); appset <- names(c0$fits)
      if (run$mode == "fe") {
        add(id, "Q0", "fitted set", paste(sort(appset), collapse = ";"), paste(sort(set), collapse = ";"), 0, setequal(set, appset))
        if (m == "fp" && !all(set %in% appset)) set <- intersect(set, appset)   # FP basis needs the page's powers
        tgt <- min(run$targetDose, max(d$dose))
        o1 <- o1_joint(m, d, w, fb, c0$fits, set, tgt, run$reference)
        caprows <- c0$rows
        for (i in seq_len(nrow(o1$rows))) {
          rr <- o1$rows[i, ]
          j <- which(vapply(caprows, function(x) identical(x$study, rr$study) && identical(x$treatment, rr$treatment) && isTRUE(all.equal(x$dose, rr$dose)) && isTRUE(all.equal(x$effect, rr$effect, tolerance = 0)), logical(1)))
          a <- if (length(j) == 1) numv(caprows[[j]]$fitted) else NA_real_
          add(id, "Q1 fitted", sprintf("%s|%s|%s", rr$study, rr$treatment, rr$dose), a, o1$fitted[i], TOL_EXACT, within_tol(a, o1$fitted[i], TOL_EXACT),
              if (length(j) != 1) "row not matched in capture" else "")
        }
        st <- c0$stats
        for (t in names(o1$targets)) {
          tg <- o1$targets[[t]]; k <- which(vapply(st, function(s) identical(s$treatment, t), logical(1)))
          a <- if (length(k) == 1) numv(st[[k]]$target) else NA_real_
          if (tg$estimable) add(id, "Q1 target", t, a, tg$value, TOL_EXACT, within_tol(a, tg$value, TOL_EXACT))
          else add(id, "nonidentified target (not gated)", t, a, "not estimable", NA, NA)
        }
      } else {
        meth <- c(dl = "DL", reml = "REML", pm = "PM", sj = "SJ", eb = "EB")[[run$mode]]
        tol <- if (meth %in% c("DL", "SJ")) TOL_EXACT else TOL_ITER
        caprows <- c0$rows
        for (t in set) {
          rr <- Filter(function(x) identical(x$treatment, t), caprows)
          ii <- which(d$treatment == t)
          off <- vapply(seq_along(ii), function(q) { r0 <- d[ii[q], ]
            j <- which(vapply(rr, function(x) identical(x$study, r0$study) && isTRUE(all.equal(x$dose, r0$dose)) && isTRUE(all.equal(x$effect, r0$effect, tolerance = 0)), logical(1)))
            if (length(j) >= 1) numv(rr[[j[1]]]$studyOffset) else NA_real_ }, numeric(1))
          a <- numv(c0$tau2ByTreatment[[t]])
          if (any(!is.finite(off)) || !(t %in% names(c0$fits))) { add(id, "Q3 tau2", t, a, "no page offsets/fit", tol, FALSE, "treatment not fitted by page"); next }
          X <- basis_fun(m, d$dose[ii], fb, c0$fits[[t]])(d$dose[ii])
          r <- o3_tau2(d$effect[ii] - off, 1 / w[ii], X, meth)
          add(id, paste("Q3 tau2", meth), t, a, r$value, tol, within_tol(a, r$value, tol), r$src)
        }
      }
    } else {
      for (t in names(c0$q4)) {
        q <- c0$q4[[t]]; pts <- as.data.frame(lapply(q$points, unlist))
        if (!length(q$points)) next
        pts <- data.frame(dose = sapply(q$points, `[[`, "dose"), value = sapply(q$points, `[[`, "value"), weight = sapply(q$points, `[[`, "weight"))
        rmin <- o4_min(pts, m, fb); a <- numv(q$sse)
        add(id, paste("Q4 SSE", m), t, a, rmin, 1e-6, is.finite(a) && a <= rmin * (1 + 1e-6) + 1e-12)
      }
    }
  }
  do.call(rbind, out)
}

# ---------- app-independent oracle self-checks ----------
oracle_selfchecks <- function(corpus, refs_split) {
  res <- list(); add <- function(item, a, r, pass) res[[length(res) + 1]] <<- data.frame(item = item, a = a, r = r, pass = pass)
  for (cfg in list(c("sample", "log_linear", 0), c("ssri", "rcs", 0), c("triptans", "log_linear", 1))) {
    d <- ds_df(corpus, cfg[1]); fb <- cfg[3] == "1"
    w <- 1 / d$se^2; set <- r_fitted_set(cfg[2], d, w, fb)
    o <- o1_joint(cfg[2], d, w, fb, list(), set, 10, "Placebo")
    dd <- o$rows; dd$w <- w[d$treatment %in% set]
    terms <- lapply(set, function(t) { B <- basis_fun(cfg[2], dd$dose[dd$treatment == t], fb, NULL)(dd$dose); B * (dd$treatment == t) })
    Z <- do.call(cbind, terms); f2 <- lm(dd$effect ~ 0 + factor(dd$study) + Z, weights = dd$w)
    add(paste("O1 = lm() formula:", paste(cfg, collapse = "/")), max(abs(o$fitted - fitted(f2))), 0, max(abs(o$fitted - fitted(f2))) < 1e-9)
  }
  set.seed(7)
  for (s in 1:3) {
    k <- 8; X <- cbind(1, runif(k)); y <- rnorm(k); v <- runif(k, .02, .2); W <- diag(1 / v)
    P <- W - W %*% X %*% solve(t(X) %*% W %*% X) %*% t(X) %*% W
    byhand <- max(0, (c(t(y) %*% P %*% y) - (k - 2)) / sum(diag(P)))
    r <- o3_tau2(y, v, X, "DL")$value; add(paste("O3 DL by hand", s), r, byhand, abs(r - byhand) < 1e-12)
  }
  for (kn in list(c(5, 10, 20), c(5, 10, 20, 40), c(1, 2.5, 4, 8))) {
    x <- c(0, 1, 3, 5, 7.5, 10, 15, 20, 30, 40, 55)
    a <- rcs_basis(x, kn, FALSE); h <- unclass(Hmisc::rcspline.eval(x, knots = kn, inclx = TRUE, norm = 0))
    dev <- max(abs(a - h)); add(paste("O1 RCS basis = Hmisc::rcspline.eval(norm=0), knots", paste(kn, collapse = "/")), dev, 0, dev < 1e-9)
  }
  set.seed(11)
  for (s in 1:3) for (M in c("DL", "REML", "PM", "SJ", "EB")) {
    k <- 10; X <- cbind(1, runif(k), runif(k)^2); y <- rnorm(k, sd = .5); v <- runif(k, .02, .2)
    a <- tau2_qr(y, v, X, M); b <- rma(yi = y, vi = v, mods = X, intercept = FALSE, method = M, control = list(threshold = 1e-12, maxiter = 10000, tol = 1e-15))$tau2
    add(paste("O3 R QR closed form = metafor (constant column)", M, s), a, b, abs(a - b) <= 1e-8 * max(1, abs(b)))
  }
  pr <- data.frame(studlab = c("s1", "s2", "s3"), treat1 = "A", treat2 = "Placebo", TE = c(.3, .5, .2), seTE = c(.1, .2, .15))
  nm <- netmeta(TE, seTE, treat1, treat2, studlab, data = pr, common = TRUE, random = FALSE, reference.group = "Placebo")
  iv <- sum(pr$TE / pr$seTE^2) / sum(1 / pr$seTE^2)
  add("O2 netmeta two-arm = IV pooling", nm$TE.common["A", "Placebo"], iv, abs(nm$TE.common["A", "Placebo"] - iv) < 1e-12)
  do.call(rbind, res)
}
