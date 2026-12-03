# P70 trace: every derived number quoted in the paper, from archive files only. Writes results/trace_numbers.txt
source("R/common.R")
L <- character(0); say <- function(...) { L <<- c(L, sprintf(...)); cat(tail(L, 1), "\n") }
for (ver in c("3.6-1", "3.7-0")) {
  f <- file.path("results", paste0("checks_", ver, ".csv")); if (!file.exists(f)) next
  den <- jsonlite::fromJSON(file.path("expected", paste0("denominators_", ver, ".json")))
  inc <- jsonlite::fromJSON(file.path("expected", paste0("inclusion_", ver, ".json")), simplifyVector = FALSE)
  ck <- read.csv(f, stringsAsFactors = FALSE)
  say("== netmeta %s: networks included %d (C %d, R %d); excluded: %s", ver, den$networks_included, den$networks_C, den$networks_R,
      paste(sprintf("%s [%s]", names(den$excluded), unlist(den$excluded)), collapse = "; "))
  say("denominators: A1 %d, A2 %d (split comparisons %d), A3 %d, total %d", den$A1, den$A2, den$split_comparisons, den$A3, den$total)
  ii <- Filter(function(z) isTRUE(z$included), inc)
  say("real networks: %s", paste(sprintf("%s (studies %d, treatments %d, designs %d, multi-arm %s, split %d)", names(ii)[sapply(ii, `[[`, "kind") == "R"],
      sapply(ii[sapply(ii, `[[`, "kind") == "R"], `[[`, "n_studies"), sapply(ii[sapply(ii, `[[`, "kind") == "R"], `[[`, "n_treatments"),
      sapply(ii[sapply(ii, `[[`, "kind") == "R"], `[[`, "n_designs"), sapply(ii[sapply(ii, `[[`, "kind") == "R"], `[[`, "multiarm"),
      sapply(ii[sapply(ii, `[[`, "kind") == "R"], `[[`, "n_split")), collapse = "; "))
  ck$kind <- ifelse(startsWith(ck$network, "C_"), "C", "R")
  for (fam in c("A1", "A2", "A3", "all")) {
    w <- if (fam == "all") ck else ck[ck$family == fam, ]
    tb <- table(factor(w$status, levels = c("pass", "fail", "error", "missing", "timeout")))
    say("%s %s: n %d, %s", ver, fam, nrow(w), paste(names(tb), tb, collapse = ", "))
    for (k in c("C", "R")) { wk <- w[w$kind == k, ]; tk <- table(factor(wk$status, levels = names(tb)))
      say("   %s networks: n %d, %s", k, nrow(wk), paste(names(tk), tk, collapse = ", ")) }
  }
  for (fam in c("A1", "A2", "A3")) for (q in unique(ck$quantity[ck$family == fam])) {
    w <- ck[ck$family == fam & ck$quantity == q, ]; tb <- table(w$status)
    d <- suppressWarnings(as.numeric(w$absdiff)); d <- d[is.finite(d)]
    say("   %s %s: %s; largest abs difference where a value exists: %s", fam, q, paste(names(tb), tb, collapse = ", "),
        if (length(d)) sprintf("%.3g", max(d)) else "none")
  }
  raw <- read.csv(file.path("results", paste0("tool_raw_", ver, ".csv")), stringsAsFactors = FALSE)
  em <- unique(raw[raw$status != "ok", c("call", "status", "message")])
  for (i in seq_len(nrow(em))) say("tool %s %s (%d networks): %s", em$call[i], em$status[i],
      sum(raw$call == em$call[i] & raw$message == em$message[i]), em$message[i])
  s1 <- raw[raw$item == "stage1", ]
  for (q in c("statistic", "df", "p_value")) say("stage1 %s values: %s", q, paste(names(table(ifelse(grepl("^[-0-9.]", s1$value[s1$quantity == q]), "number", s1$value[s1$quantity == q]))),
      table(ifelse(grepl("^[-0-9.]", s1$value[s1$quantity == q]), "number", s1$value[s1$quantity == q])), collapse = ", "))
  say("stage2 rows with values: %d; stage2_empty networks: %d", sum(raw$item == "stage2" & raw$quantity == "direct"), sum(raw$item == "stage2_empty"))
  mu <- read.csv(file.path("results", paste0("mutants_", ver, ".csv")), stringsAsFactors = FALSE)
  for (i in seq_len(nrow(mu))) say("defect %s (target %s): fails in target %d, all %d, detected %s", mu$defect[i], mu$target[i], mu$fails_in_target[i], mu$total_fails[i], mu$detected[i])
  cc <- read.csv(file.path("results", paste0("control_checks_", ver, ".csv")), stringsAsFactors = FALSE)
  pc <- cc[cc$who == "__control_correct", ]; d <- suppressWarnings(as.numeric(pc$absdiff))
  say("positive control: %d of %d pass; largest abs difference %.3g", sum(pc$status == "pass"), nrow(pc), max(d, na.rm = TRUE))
  for (k in c("A2_M6_changed")) NULL
  sc <- readLines(file.path("expected", paste0("selfcheck_", ver, ".txt"))); for (s in sc) say("%s", s)
}
if (file.exists("results/descriptive.csv")) {
  de <- read.csv("results/descriptive.csv", stringsAsFactors = FALSE)
  say("== descriptive (netmeta 3.6-1): %d calls on %d networks", nrow(de), length(unique(de$network)))
  for (m in unique(de$method)) { w <- de[de$method == m, ]; tb <- table(w$status)
    say("%s: %s", m, paste(names(tb), tb, collapse = ", "))
    em <- table(w$message[w$status != "ok"]); for (i in seq_along(em)) say("   %d x: %s", em[i], names(em)[i])
    ok <- w[w$status == "ok", ]; if (nrow(ok)) say("   ok summaries: %s", paste(sprintf("%s [%s]", ok$network, ok$summary), collapse = "; ")) }
  cc <- de[de$method == "contrast_inconsistency" & de$status == "ok", ]
  nf <- as.integer(sub("flagged contrasts ", "", cc$summary))
  d0 <- grepl("^C_.*_d0_", cc$network)
  say("contrast model: flagged >= 1 contrast in %d of %d networks; constructed without added inconsistency: %d of %d; constructed with: %d of %d; data sets: %d of %d",
      sum(nf > 0), nrow(cc), sum(nf[d0] > 0), sum(d0), sum(nf[grepl("_d06_", cc$network)] > 0), sum(grepl("_d06_", cc$network)),
      sum(nf[!grepl("^C_", cc$network)] > 0), sum(!grepl("^C_", cc$network)))
}
a <- read.csv("expected/ref_N_3.6-1.csv", colClasses = "character"); b <- read.csv("expected/ref_N_3.7-0.csv", colClasses = "character")
same <- nrow(a) == nrow(b) && all(a[, 1:5] == b[, 1:5]); va <- as.numeric(a$value); vb <- as.numeric(b$value)
say("== netmeta 3.6-1 vs 3.7-0 references: same rows %s; %d values; largest abs difference %.3g; largest scaled %.3g", same, nrow(a),
    max(abs(va - vb)), max(abs(va - vb) / pmax(1, abs(va))))
pb <- a[a$quantity == "p_between", ]; pv <- as.numeric(pb$value)
say("netmeta between-designs p < 0.025: %d of %d (C delta 0.6: %d of %d; C delta 0: %d of %d; real: %d of %d); p < 0.05: %d",
    sum(pv < 0.025), length(pv), sum(pv < 0.025 & grepl("_d06_", pb$network)), sum(grepl("_d06_", pb$network)),
    sum(pv < 0.025 & grepl("_d0_", pb$network)), sum(grepl("_d0_", pb$network)), sum(pv < 0.025 & !grepl("^C_", pb$network)),
    sum(!grepl("^C_", pb$network)), sum(pv < 0.05))
if (file.exists("results/posthoc_checks_3.6-1.csv")) {
  ph <- read.csv("results/posthoc_checks_3.6-1.csv", stringsAsFactors = FALSE)
  say("== POST HOC (A5, not gated), netmeta 3.6-1")
  for (pt in c("P1", "P2", "P3", "P4")) { w <- ph[ph$part == pt, ]; tb <- table(paste(w$quantity, w$status))
    say("%s: %s", pt, paste(names(tb), tb, collapse = "; "))
    m <- unique(w$message[w$message != ""]); for (mm in m) say("   %s message: %s (%d rows)", pt, mm, sum(w$message == mm)) }
  rc <- readLines("results/root_causes_3.6-1.txt"); for (r in rc[!startsWith(rc, "[1] \"3")]) say("   root cause: %s", r)
}
writeLines(L, "results/trace_numbers.txt")
