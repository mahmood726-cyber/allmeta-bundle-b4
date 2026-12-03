# Builds corpus/corpus.json: synthetic networks S01-S11 (seed 20261103) and the repository's 13 exported netmeta datasets.
# Run from the archive root:  Rscript --no-environ R/build_corpus.R
source("R/common.R")
suppressPackageStartupMessages({ library(jsonlite); library(meta) })
set.seed(20261103)
rows <- function(study, t1, t2, te, se) data.frame(study = study, treat1 = t1, treat2 = t2, effect = te, se = se,
                                                    stringsAsFactors = FALSE)
truth <- c(A = 0, B = -0.2, C = -0.45, D = -0.3, E = -0.6, F = -0.1)
two_arm <- function(pairs, nstud, prefix, shift = NULL) {
  out <- list(); k <- 0
  for (i in seq_len(nrow(pairs))) for (s in seq_len(nstud[i])) {
    k <- k + 1; a <- pairs[i, 1]; b <- pairs[i, 2]
    se <- round(runif(1, 0.08, 0.30), 4)
    te <- truth[[a]] - truth[[b]] + rnorm(1, 0, se)
    if (!is.null(shift) && i == shift$pair) te <- te + shift$delta
    out[[k]] <- rows(sprintf("%s%02d", prefix, k), a, b, round(te, 6), se)
  }
  do.call(rbind, out)
}
pairs_of <- function(tr) t(combn(tr, 2))
arm_study <- function(id, trts) {          # arm-level MD data -> all pairwise contrasts via meta::pairwise
  n <- sample(40:120, length(trts), replace = TRUE); sd <- round(runif(length(trts), 0.8, 1.6), 3)
  m <- round(-truth[trts] + rnorm(length(trts), 0, sd / sqrt(n)), 4)
  arms <- data.frame(studlab = id, treat = trts, mean = m, sd = sd, n = n, stringsAsFactors = FALSE)
  pw <- pairwise(treat = treat, mean = mean, sd = sd, n = n, studlab = studlab, data = arms, sm = "MD")
  rows(as.character(pw$studlab), as.character(pw$treat1), as.character(pw$treat2), as.numeric(pw$TE), as.numeric(pw$seTE))
}
S <- list()
S$S01 <- two_arm(rbind(c("A","B"), c("A","C"), c("A","D")), c(2, 2, 2), "s")
S$S02 <- two_arm(pairs_of(c("A","B","C")), c(1, 1, 1), "s", shift = list(pair = 3, delta = 0.6))
S$S03 <- two_arm(pairs_of(c("A","B","C")), c(3, 3, 3), "s", shift = list(pair = 2, delta = 0.4))
S$S04 <- two_arm(pairs_of(c("A","B","C","D")), rep(1, 6), "s", shift = list(pair = 6, delta = 0.8))
S$S05 <- two_arm(pairs_of(c("A","B","C","D","E")), rep(2, 10), "s", shift = list(pair = 4, delta = 0.5))
ring <- rbind(c("A","B"), c("B","C"), c("C","D"), c("D","E"), c("E","F"), c("A","F"), c("A","D"), c("B","E"))
S$S06 <- two_arm(ring, c(1, 2, 3, 1, 2, 3, 1, 2), "s", shift = list(pair = 7, delta = 0.7))
S$S07 <- rbind(arm_study("m1", c("A","B","C")), arm_study("m2", c("A","B","D")),
               two_arm(rbind(c("A","C"), c("B","D"), c("C","D")), c(2, 1, 2), "s"))
S$S08 <- rbind(arm_study("m1", c("A","B","C","D")),
               two_arm(rbind(c("A","B"), c("A","C"), c("B","D"), c("C","E"), c("A","E")), c(1, 2, 1, 2, 1), "s"))
S$S09 <- rows(c("S1","S2","S3","S4","S5","S6"), c("A","B","C","A","B","A"), c("B","C","D","C","D","D"),
              c(1, 1, 1, 2, 2, 6), rep(0.30, 6))              # repository CLI --example network, verbatim
S$S10 <- rbind(two_arm(pairs_of(c("A","B","C")), c(1, 1, 1), "s"), rows(c("t1","t2"), c("D","D"), c("E","E"), c(0.1, 0.2), c(0.2, 0.25)))
S$S11 <- rows(c("s1","s2","s3"), c("A","B","A"), c("B","C","C"), c(0.2, 0.1, 0.35), c(0.1, 0, 0.12))
expect <- c(S10 = "refuse", S11 = "refuse")
real_dir <- "corpus/real"
real <- sort(sub("\\.csv$", "", list.files(real_dir, pattern = "\\.csv$")), method = "radix")
stopifnot(length(real) == 13)
nets <- list()
for (nm in names(S)) nets[[nm]] <- list(id = nm, kind = "synthetic", expect = if (nm %in% names(expect)) expect[[nm]] else "value",
                                       rows = S[[nm]])
for (i in seq_along(real)) {
  d <- read.csv(file.path(real_dir, paste0(real[i], ".csv")), stringsAsFactors = FALSE, colClasses = c(study = "character", treat1 = "character",
                                                                                         treat2 = "character"))
  nets[[sprintf("R%02d", i)]] <- list(id = sprintf("R%02d", i), kind = "real", dataset = real[i], expect = "value",
                                     rows = d[, c("study", "treat1", "treat2", "effect", "se")])
}
writeLines(toJSON(list(seed = 20261103, networks = unname(nets)), digits = NA, auto_unbox = TRUE, pretty = TRUE),
           "corpus/corpus.json", useBytes = TRUE)
cat("corpus:", length(nets), "networks (", sum(sapply(nets, function(x) nrow(x$rows))), "rows )\n")
