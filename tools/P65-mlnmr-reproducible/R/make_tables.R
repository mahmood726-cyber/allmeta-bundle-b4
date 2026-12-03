# Derived tables. Sources checks-fixed.csv and the corpus; nothing here changes a gate count.
source("R/common.R")
nets <- read_nets()
# E4 uses an adaptive continuity correction (arm n / total n) in studies with a zero cell. This closed form applies that rule
# and is compared with E4, to show that the rule is the whole of the E4 difference from netmeta on common-effect NMA.
sweeting_fit <- function(net) {
  d <- long_of(net); ref <- net$reference; trts <- setdiff(sort(unique(d$trt)), ref)
  y <- c(); X <- NULL; L <- list(); nz <- 0
  for (s in unique(d$study)) {
    x <- d[d$study == s, ]; x <- x[order(x$arm_id), ]
    z <- any(x$value <= 0 | x$n - x$value <= 0); nz <- nz + z
    cc <- if (z) x$n / sum(x$n) else rep(0, nrow(x))
    r <- x$value + cc; nr <- x$n - x$value + cc; m <- log(r / nr); v <- 1 / r + 1 / nr
    k <- nrow(x) - 1; V <- matrix(v[1], k, k); diag(V) <- v[1] + v[-1]
    Xs <- matrix(0, k, length(trts), dimnames = list(NULL, trts))
    for (i in seq_len(k)) { if (x$trt[i + 1] != ref) Xs[i, x$trt[i + 1]] <- 1; if (x$trt[1] != ref) Xs[i, x$trt[1]] <- Xs[i, x$trt[1]] - 1 }
    y <- c(y, m[-1] - m[1]); X <- rbind(X, Xs); L[[s]] <- V
  }
  n <- length(y); V <- matrix(0, n, n); p <- 0
  for (a in L) { q <- nrow(a); V[(p + 1):(p + q), (p + 1):(p + q)] <- a; p <- p + q }
  Vi <- solve(V); C <- solve(t(X) %*% Vi %*% X); b <- drop(C %*% t(X) %*% Vi %*% y)
  list(est = b, se = sqrt(diag(C)), zero_studies = nz)
}
ch <- read.csv("results/checks-fixed.csv", stringsAsFactors = FALSE)
rows <- list(); zero <- character(0)
for (net in nets) {
  if (!"T1" %in% unlist(net$tags) || net$measure != "binary") next
  f <- sweeting_fit(net); if (f$zero_studies > 0) zero <- c(zero, net$id)
  e <- ch[ch$tier == "T1" & ch$engine == "E4" & ch$net == net$id, ]
  dev <- max(abs(c(e$value[e$quantity == "effect"] - f$est[e$label[e$quantity == "effect"]],
                   e$value[e$quantity == "se"] - f$se[e$label[e$quantity == "se"]])))
  rows[[length(rows) + 1]] <- data.frame(net = net$id, studies_with_zero_cell = f$zero_studies, max_abs_dev_E4_vs_closed_form = dev,
                                         T1_pass = sum(e$pass), T1_n = nrow(e))
}
sw <- do.call(rbind, rows); write.csv(sw, "results/e4_sweeting_check.csv", row.names = FALSE); print(sw, row.names = FALSE)
f <- ch[!ch$pass, ]
cause <- ifelse(f$engine == "E4" & f$tier %in% c("T1", "T2") & f$net %in% zero, "E4 adaptive continuity correction, netmeta uses 0.5",
         ifelse(f$engine == "E3" & f$net == "ag3", "E3 refuses a network with equal covariate means across arms",
         ifelse(f$engine == "E3", "E3 reduces IPD to arm means, within-trial information not used (L1)", "UNATTRIBUTED")))
a <- aggregate(list(rows = rep(1, nrow(f))), list(cause = cause, tier = f$tier, engine = f$engine), sum)
write.csv(a, "results/failure_attribution.csv", row.names = FALSE); print(a, row.names = FALSE)
cat("unattributed:", sum(cause == "UNATTRIBUTED"), "\n")
m <- ch[ch$tier == "T5" & grepl("^ml", ch$net), c("net", "quantity", "label", "oracle", "value", "tol", "status")]
names(m)[4:5] <- c("closed_form", "E3")
write.csv(m, "results/ml_deviation.csv", row.names = FALSE)
if (any(cause == "UNATTRIBUTED")) quit(status = 1L)
