# P70 positive control and planted defects (PREREG 5). Synthetic: never counted with the tool.
# Each returns the tool's output shape: list(stage1 = list(statistic, df, p_value), stage2 = data.frame, observed_statistic).

control_parts <- function(x, mode = "common") {
  tr <- x$trts; D <- x[[paste0("TE.direct.", mode)]]; Ds <- x[[paste0("seTE.direct.", mode)]]
  I <- x[[paste0("TE.indirect.", mode)]]; Is <- x[[paste0("seTE.indirect.", mode)]]
  rows <- list()
  for (i in seq_along(tr)) for (j in seq_along(tr)) if (i < j) {
    a <- tr[i]; b <- tr[j]
    if (is.na(D[a, b]) || is.na(I[a, b])) next
    rows[[length(rows) + 1]] <- data.frame(treat1 = a, treat2 = b, direct = D[a, b], direct_se = Ds[a, b],
      indirect = I[a, b], indirect_se = Is[a, b], stringsAsFactors = FALSE)
  }
  if (!length(rows)) return(data.frame(treat1 = character(0), treat2 = character(0)))
  do.call(rbind, rows)
}
finish_split <- function(s, se_diff = sqrt(s$direct_se^2 + s$indirect_se^2)) {
  s$difference <- s$direct - s$indirect; s$z_statistic <- s$difference / se_diff
  s$p_value <- 2 * pnorm(-abs(s$z_statistic)); s
}
control_correct <- function(x) {
  list(stage1 = list(statistic = x$Q.inconsistency, df = x$df.Q.inconsistency, p_value = x$pval.Q.inconsistency),
       stage2 = finish_split(control_parts(x)), observed_statistic = x$Q.inconsistency)
}
control_mutant <- function(x, m) {
  out <- control_correct(x)
  if (m == "M1") { qw <- netmeta::decomp.design(x)$Q.decomp["Within designs", "Q"]
    out$stage1$statistic <- qw; out$observed_statistic <- qw }
  if (m == "M2") { d <- x$df.Q.inconsistency - 1; out$stage1$df <- d
    out$stage1$p_value <- pchisq(x$Q.inconsistency, d, lower.tail = FALSE) }
  if (m == "M3") { s <- control_parts(x); out$stage2 <- finish_split(s, se_diff = s$direct_se) }
  if (m == "M4") { s <- control_parts(x)
    if (nrow(s)) { s$indirect <- mapply(function(a, b) x$TE.common[a, b], s$treat1, s$treat2)
      s$indirect_se <- mapply(function(a, b) x$seTE.common[a, b], s$treat1, s$treat2) }
    out$stage2 <- finish_split(s) }
  if (m == "M5") { s <- out$stage2; t1 <- s$treat1; s$treat1 <- s$treat2; s$treat2 <- t1; out$stage2 <- s }
  if (m == "M6") out$stage2 <- finish_split(control_parts(x, "random"))
  out
}
MUTANTS <- c(M1 = "A1,A3", M2 = "A1", M3 = "A2", M4 = "A2", M5 = "A2", M6 = "A2")
