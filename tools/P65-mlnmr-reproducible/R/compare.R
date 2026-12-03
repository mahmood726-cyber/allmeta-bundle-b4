# Scoring. An absent or refused engine row is a FAIL. T4 rows hold differences whose target is zero.
key_of <- function(x) paste(x$tier, x$engine, x$net, x$case, x$quantity, x$label, sep = "|")
score <- function(oracle, eng) {
  val <- suppressWarnings(as.numeric(eng$value)); names(val) <- key_of(eng)
  oracle$value <- unname(val[key_of(oracle)])
  isT4 <- oracle$tier == "T4"
  oracle$dev <- ifelse(isT4, abs(oracle$value), abs(oracle$value - oracle$oracle))
  oracle$pass <- !is.na(oracle$dev) & oracle$dev <= oracle$tol
  oracle$status <- ifelse(is.na(oracle$value), "ABSENT_OR_REFUSED", ifelse(oracle$pass, "pass", "fail"))
  oracle
}
# T6 keys. Two comparands for each multinma quantity:
#   T6o  reference standing: netmeta or the closed-form model against the multinma posterior
#   T6e  the engine against the multinma posterior
# Mean tolerance 4*MCSE + 2% of posterior SD; SD tolerance 5% of SD + 4*SE(SD), SE(SD) = SD/sqrt(2*ESS).
t6_keys <- function(mn, oracle) {
  rows <- list()
  for (i in seq_len(nrow(mn))) {
    p <- mn$parameter[i]; net <- mn$case[i]
    if (grepl("^d\\[", p)) { lab <- sub("^d\\[(.*)\\]$", "\\1", p); q <- "d" }
    else if (p == "beta[cv]") { lab <- "-"; q <- "gamma" }
    else if (grepl("^beta\\[\\.trt.*:cv\\]$", p)) { lab <- sub("^beta\\[\\.trt(.*):cv\\]$", "\\1", p); q <- "beta" }
    else stop("unmapped multinma parameter ", p)
    tm <- 4 * mn$sd[i] / sqrt(mn$Bulk_ESS[i]) + 0.02 * mn$sd[i]
    ts <- 0.05 * mn$sd[i] + 4 * mn$sd[i] / sqrt(2 * mn$Bulk_ESS[i])
    rows[[length(rows) + 1]] <- data.frame(net = net, q = q, lab = lab, post_mean = mn$mean[i], post_sd = mn$sd[i], tm = tm, ts = ts, stringsAsFactors = FALSE)
  }
  do.call(rbind, rows)
}
t6_score <- function(k, oracle_scored) {
  # reference value and engine value for each key come from the deterministic tiers
  out <- list()
  find <- function(net, q, lab) {
    if (net == "parkinsons") {
      r <- oracle_scored[oracle_scored$tier == "T1" & oracle_scored$engine == "E1" & oracle_scored$net == net & oracle_scored$label == lab &
                         oracle_scored$quantity == (if (q == "d") "effect" else "se"), ]
    } else r <- oracle_scored[oracle_scored$tier == "T5" & oracle_scored$net == net & oracle_scored$quantity == q & oracle_scored$label == lab, ]
    if (nrow(r) != 1) stop("T6 lookup failed: ", net, q, lab)
    r
  }
  for (i in seq_len(nrow(k))) {
    x <- k[i, ]
    for (pair in list(list(q = x$q, post = x$post_mean, tol = x$tm), list(q = paste0(x$q, "_se"), post = x$post_sd, tol = x$ts))) {
      r <- find(x$net, if (pair$q == "d_se" && x$net == "parkinsons") "d_se" else pair$q, x$lab)
      for (w in c("T6o", "T6e")) {
        v <- if (w == "T6o") r$oracle else r$value
        dev <- abs(v - pair$post)
        out[[length(out) + 1]] <- data.frame(tier = w, engine = if (x$net == "parkinsons") "E1" else "E3", net = x$net, case = "bayes", quantity = pair$q,
          label = x$lab, oracle = pair$post, tol = pair$tol, value = v, dev = dev, pass = !is.na(dev) & dev <= pair$tol,
          status = if (is.na(v)) "ABSENT_OR_REFUSED" else if (!is.na(dev) && dev <= pair$tol) "pass" else "fail", stringsAsFactors = FALSE)
      }
    }
  }
  do.call(rbind, out)
}
tally <- function(s) {
  a <- aggregate(pass ~ tier + engine, s, function(p) c(pass = sum(p), n = length(p)))
  data.frame(tier = a$tier, engine = a$engine, pass = a$pass[, "pass"], n = a$pass[, "n"])
}
