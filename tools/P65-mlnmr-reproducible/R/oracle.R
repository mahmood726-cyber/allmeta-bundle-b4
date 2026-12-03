# Deterministic references: netmeta (T1, T2), closed-form bias model and metafor (T3, T3x), closed-form ML model (T5),
# and the key list for the metamorphic tier (T4). Writes results/oracle.csv and results/pairwise/<net>.csv.
source("R/common.R")
suppressPackageStartupMessages({library(netmeta); library(meta); library(metafor); library(jsonlite)})
check_versions(need_stan = FALSE)
nets <- read_nets()
dir.create("results/pairwise", showWarnings = FALSE, recursive = TRUE)
TOL_X <- 1e-9; TOL_I <- 1e-4
out <- list()
emit <- function(tier, engine, net, case, quantity, label, value, tol) {
  out[[length(out) + 1]] <<- data.frame(tier, engine, net, case, quantity, label, oracle = value,
                                        tol = tol * max(1, abs(value)), stringsAsFactors = FALSE)
}
emit_abs <- function(tier, engine, net, case, quantity, label, value, tol) {
  out[[length(out) + 1]] <<- data.frame(tier, engine, net, case, quantity, label, oracle = value, tol = tol, stringsAsFactors = FALSE)
}
for (net in nets) {
  if (!"T1" %in% unlist(net$tags)) next
  d <- long_of(net); ref <- net$reference
  if (net$measure == "continuous") {
    d$sd <- d$se * sqrt(d$n)
    pw <- quiet(meta::pairwise(treat = trt, mean = value, sd = sd, n = n, studlab = study, data = d, sm = "MD"))
    sm <- "MD"
  } else {
    pw <- quiet(meta::pairwise(treat = trt, event = value, n = n, studlab = study, data = d, sm = "OR", allstudies = TRUE))
    sm <- "OR"
  }
  pw <- pw[is.finite(pw$TE) & is.finite(pw$seTE), ]
  write.csv(data.frame(study = pw$studlab, t1 = pw$treat2, t2 = pw$treat1, est = sprintf("%.17g", pw$TE), se = sprintf("%.17g", pw$seTE)),
            file.path("results/pairwise", paste0(net$id, ".csv")), row.names = FALSE, quote = FALSE)
  fd <- quiet(netmeta(pw$TE, pw$seTE, pw$treat1, pw$treat2, pw$studlab, sm = sm, reference.group = ref, common = TRUE, random = TRUE, method.tau = "DL"))
  # A2: the pairwise object is passed so that netmeta's REML keeps the multi-arm sampling covariance (calcV)
  fr <- tryCatch(quiet(netmeta(pw, reference.group = ref, common = TRUE, random = TRUE, method.tau = "REML")),
    error = function(e) { cat("netmeta REML reference unavailable:", net$id, "-", conditionMessage(e), "
"); NULL })
  trts <- setdiff(fd$trts, ref)
  for (t in trts) {
    for (e in c("E1", "E4", "E5")) {
      emit("T1", e, net$id, "common", "effect", t, fd$TE.common[t, ref], TOL_X)
      emit("T1", e, net$id, "common", "se", t, fd$seTE.common[t, ref], TOL_X)
    }
    emit("T2", "E5", net$id, "gdl", "effect", t, fd$TE.random[t, ref], TOL_X)
    emit("T2", "E5", net$id, "gdl", "se", t, fd$seTE.random[t, ref], TOL_X)
    if (!is.null(fr)) {
      for (e in c("E1", "E4")) emit("T2", e, net$id, "reml", "effect", t, fr$TE.random[t, ref], TOL_I)
      emit("T2", "E1", net$id, "reml", "se", t, fr$seTE.random[t, ref], TOL_I)
    }
  }
  emit("T2", "E5", net$id, "gdl", "tau", "-", fd$tau, TOL_X)
  if (!is.null(fr)) for (e in c("E1", "E4")) emit("T2", e, net$id, "reml", "tau", "-", fr$tau, TOL_I)
}

# ---- T3: closed-form design-stratified model, written from the stated model, not from the engines' code ----
blocks_of <- function(net) {
  d <- long_of(net); ref <- net$reference; trts <- setdiff(sort(unique(d$trt)), ref)
  ys <- list(); Xs <- list(); Vs <- list(); zs <- list(); sid <- integer(0)
  for (s in unique(d$study)) {
    x <- d[d$study == s, ]; x <- x[order(x$arm_id), ]
    if (net$measure == "continuous") { m <- x$value; v <- x$se^2 } else {
      r <- x$value; nr <- x$n - x$value
      if (any(r <= 0 | nr <= 0)) stop("T3 network has a zero cell: ", net$id, " ", s)
      m <- log(r / nr); v <- 1 / r + 1 / nr
    }
    k <- nrow(x) - 1
    V <- matrix(v[1], k, k); diag(V) <- v[1] + v[-1]
    X <- matrix(0, k, length(trts), dimnames = list(NULL, trts))
    for (i in seq_len(k)) {
      if (x$trt[i + 1] != ref) X[i, x$trt[i + 1]] <- X[i, x$trt[i + 1]] + 1
      if (x$trt[1] != ref) X[i, x$trt[1]] <- X[i, x$trt[1]] - 1
    }
    ys[[s]] <- m[-1] - m[1]; Xs[[s]] <- X; Vs[[s]] <- V
    zs[[s]] <- rep(as.numeric(x$design[1] != "rct"), k); sid <- c(sid, rep(match(s, unique(d$study)), k))
  }
  bd <- function(L) { n <- sum(vapply(L, nrow, 1L)); M <- matrix(0, n, n); c <- 0
    for (a in L) { q <- nrow(a); M[(c + 1):(c + q), (c + 1):(c + q)] <- a; c <- c + q }; M }
  G <- bd(lapply(Vs, function(a) { n <- nrow(a); (diag(n) + matrix(1, n, n)) / 2 }))
  list(y = unlist(ys, use.names = FALSE), X = do.call(rbind, Xs), z = unlist(zs, use.names = FALSE), V = bd(Vs), G = G, sid = sid, trts = trts)
}
reml_tau <- function(y, X, V, G) {
  f <- function(t) { M <- V + t^2 * G; Mi <- solve(M); I <- t(X) %*% Mi %*% X; b <- solve(I, t(X) %*% Mi %*% y); r <- y - X %*% b
    0.5 * (as.numeric(determinant(M)$modulus) + as.numeric(determinant(I)$modulus) + sum(r * (Mi %*% r))) }
  o <- optimize(f, c(0, 10), tol = 1e-9)
  if (f(0) <= o$objective) 0 else o$minimum
}
fit_bias <- function(b, sd_prior, re) {
  X <- cbind(b$X, nrs = b$z); y <- b$y; tau <- 0
  if (re && length(y) > ncol(X)) tau <- reml_tau(y, X, b$V, b$G)
  M <- b$V + tau^2 * b$G; Mi <- solve(M); P <- diag(c(rep(0, ncol(b$X)), 1 / sd_prior^2))
  C <- solve(t(X) %*% Mi %*% X + P); est <- C %*% t(X) %*% Mi %*% y
  list(est = drop(est), se = sqrt(diag(C)), tau = tau, names = colnames(X))
}
for (net in nets) {
  if (!"T3" %in% unlist(net$tags)) next
  b <- blocks_of(net)
  if (all(b$z == 0)) stop("no nrs rows: ", net$id)
  for (sdp in c(0.25, 1)) for (re in c(FALSE, TRUE)) {
    f <- fit_bias(b, sdp, re); case <- sprintf("%s_sd%s", if (re) "reml" else "fixed", sdp)
    tol <- if (re) TOL_I else TOL_X
    for (e in c("E2", "E4")) {
      for (i in seq_along(f$names)) {
        lab <- f$names[i]
        emit("T3", e, net$id, case, "effect", lab, f$est[i], tol)
        if (!(e == "E4" && re)) emit("T3", e, net$id, case, "se", lab, f$se[i], tol)
      }
      if (re) emit("T3", e, net$id, case, "tau", "-", f$tau, tol)
    }
  }
  # external check at an effectively flat bias prior against metafor
  X <- cbind(b$X, nrs = b$z); row <- factor(ave(b$sid, b$sid, FUN = seq_along)); sid <- factor(b$sid)
  fe <- quiet(rma.mv(b$y, b$V, mods = ~ X - 1, method = "FE"))
  for (e in c("E2", "E4")) for (i in seq_len(ncol(X))) {
    emit("T3x", e, net$id, "fixed_sd10000", "effect", colnames(X)[i], fe$beta[i], 1e-5)
    emit("T3x", e, net$id, "fixed_sd10000", "se", colnames(X)[i], fe$se[i], 1e-5)
  }
  re <- tryCatch(quiet(rma.mv(b$y, b$V, mods = ~ X - 1, random = ~ row | sid, struct = "CS", rho = 0.5, method = "REML",
                              control = list(rel.tol = 1e-9, iter.max = 5000))),
                 error = function(e) { cat("metafor REML reference unavailable:", net$id, "-", conditionMessage(e), "
"); NULL })
  if (!is.null(re)) for (e in c("E2", "E4")) {
    for (i in seq_len(ncol(X))) emit("T3x", e, net$id, "reml_sd10000", "effect", colnames(X)[i], re$beta[i], 1e-4)
    emit("T3x", e, net$id, "reml_sd10000", "tau", "-", sqrt(re$tau2), 1e-4)
  }
}

# ---- T4: metamorphic keys. Each engine row holds the difference from the engine's own base case; the target is zero. ----
keys4 <- function(engine, net, model, tol, labs) {
  nr <- labs[grepl("^T", labs)]; ref2 <- nr[1]
  for (tr in c("armrev", "studyperm")) for (l in labs) for (q in c("effect", "se"))
    emit_abs("T4", engine, net$id, paste(model, tr, sep = "_"), q, l, NA_real_, tol)
  for (l in nr) emit_abs("T4", engine, net$id, paste(model, "refchange", sep = "_"), "effect", l, NA_real_, tol)
  emit_abs("T4", engine, net$id, paste(model, "refchange", sep = "_"), "se", ref2, NA_real_, tol)
}
for (net in nets) {
  if (!"T4" %in% unlist(net$tags)) next
  trts <- sort(unique(long_of(net)$trt)); nr <- setdiff(trts, net$reference)
  for (e in c("E1", "E4")) keys4(e, net, "fixed", TOL_X, nr)
  keys4("E1", net, "reml", TOL_I, nr)
  keys4("E2", net, "fixed", TOL_X, c(nr, "nrs"))
  keys4("E2", net, "reml", TOL_I, c(nr, "nrs"))
  keys4("E4", net, "biasfixed", TOL_X, c(nr, "nrs"))
}

# ---- T5: closed-form full-likelihood model with study intercepts, IPD rows individual, AgD rows arm means ----
ml_long <- function(net) {
  rows <- list(); j <- 0
  for (s in net$studies) { j <- j + 1
    for (a in s$arms) {
      if (isTRUE(s$ipd)) rows[[length(rows) + 1]] <- data.frame(sj = j, trt = a$trt, y = unlist(a$y), x = unlist(a$x), se = NA_real_, ipd = TRUE)
      else rows[[length(rows) + 1]] <- data.frame(sj = j, trt = a$trt, y = a$value, x = a$xmean, se = a$se, ipd = FALSE)
    }
  }
  do.call(rbind, rows)
}
fit_ml <- function(net) {
  d <- ml_long(net); trts <- setdiff(sort(unique(d$trt)), net$reference)
  mu <- outer(d$sj, sort(unique(d$sj)), "==") * 1
  D <- outer(d$trt, trts, "==") * 1; colnames(D) <- trts
  B <- D * d$x; colnames(B) <- paste0("b_", trts)
  X <- cbind(mu, gamma = d$x, D, B)
  bal <- qr(X)$rank < ncol(X)
  if (bal) X <- X[, colnames(X) != "gamma"]
  if (qr(X)$rank < ncol(X)) stop("closed-form model unidentified: ", net$id)
  w <- ifelse(d$ipd, 1, 1 / d$se^2)
  for (it in 1:200) {
    b <- solve(t(X) %*% (X * w), t(X) %*% (d$y * w)); r <- drop(d$y - X %*% b); w0 <- w
    for (j in unique(d$sj[d$ipd])) { i <- d$ipd & d$sj == j; p <- 2 * length(unique(d$trt[i]))
      w[i] <- 1 / (sum(r[i]^2) / (sum(i) - p)) }
    if (max(abs(w - w0)) < 1e-12) break
  }
  C <- solve(t(X) %*% (X * w)); b <- drop(C %*% t(X) %*% (d$y * w)); names(b) <- colnames(X)
  list(b = b, se = setNames(sqrt(diag(C)), colnames(X)), trts = trts, balanced = bal)
}
ml_rows <- list()
for (net in nets) {
  if (!"T5" %in% unlist(net$tags)) next
  f <- fit_ml(net)
  exact <- grepl("^ag", net$id)
  put <- function(q, lab, nm) {
    se <- f$se[[nm]]
    if (exact) { emit("T5", "E3", net$id, "ml", q, lab, f$b[[nm]], TOL_X); emit("T5", "E3", net$id, "ml", paste0(q, "_se"), lab, se, TOL_X) }
    else { emit_abs("T5", "E3", net$id, "ml", q, lab, f$b[[nm]], 0.1 * se); emit_abs("T5", "E3", net$id, "ml", paste0(q, "_se"), lab, se, 0.1 * se) }
  }
  for (t in f$trts) { put("d", t, t); put("beta", t, paste0("b_", t)) }
  if (!f$balanced) put("gamma", "-", "gamma")
}
o <- do.call(rbind, out)
write.csv(o, "results/oracle.csv", row.names = FALSE, na = "")
cat("oracle rows:", nrow(o), "\n"); print(table(o$tier, o$engine))
