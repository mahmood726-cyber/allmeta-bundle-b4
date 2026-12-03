# Builds corpus/networks.json from the R packages' own data plus seeded synthetic networks.
# Real data sets are used as numerical parity inputs only; they are not a worked example.
source("R/common.R")
suppressPackageStartupMessages({library(jsonlite)})
R6 <- function(x) round(x, 6)
nd <- function(x) { e <- new.env(); data(list = x, package = "netmeta", envir = e); e[[x]] }
make_net <- function(id, kind, source, measure, d, tags, seed = 0L) {
  # d: data.frame(study, trt, n, value, se, design)
  labs <- sort(unique(as.character(d$trt))); map <- setNames(sprintf("T%02d", seq_along(labs)), labs)
  d$trt <- unname(map[as.character(d$trt)])
  sl <- sort(unique(as.character(d$study))); smap <- setNames(sprintf("S%03d", seq_along(sl)), sl)
  d$study <- unname(smap[as.character(d$study)])
  if (anyDuplicated(d[, c("study", "trt")])) stop(id, ": duplicate treatment within study")
  studies <- lapply(sort(unique(d$study)), function(s) {
    x <- d[d$study == s, ]; x <- x[order(x$trt), ]
    list(study_id = s, design = x$design[1], arms = lapply(seq_len(nrow(x)), function(i) {
      a <- list(arm_id = sprintf("a%02d", i), trt = x$trt[i], n = as.integer(x$n[i]), value = x$value[i])
      if (measure == "continuous") a$se <- x$se[i]
      a }))
  })
  list(id = id, kind = kind, source = source, measure = measure, reference = "T01", tags = as.list(tags),
       seed = seed, labels = as.list(map), studies = studies)
}
# Pseudo-design labels on real networks: every third study is labelled nrs. This is a test input, not a real design.
pseudo <- function(study) { u <- sort(unique(as.character(study))); ifelse(match(as.character(study), u) %% 3 == 0, "nrs", "rct") }
nets <- list()
dd <- multinma::parkinsons
nets$parkinsons <- make_net("parkinsons", "real", "multinma::parkinsons", "continuous",
  data.frame(study = sprintf("%02d", dd$studyn), trt = sprintf("%02d", dd$trtn), n = dd$n, value = dd$y, se = dd$se, design = pseudo(dd$studyn)),
  c("T1", "T2", "T3", "T4"))
bin <- function(id, src, st, tr, r, n, tags) {
  keep <- !is.na(r) & !is.na(n)
  make_net(id, "real", src, "binary", data.frame(study = as.character(st)[keep], trt = as.character(tr)[keep], n = n[keep],
           value = r[keep], se = NA_real_, design = pseudo(as.character(st)[keep])), tags)
}
s <- multinma::smoking;       nets$smoking <- bin("smoking", "multinma::smoking", sprintf("%03d", s$studyn), s$trtc, s$r, s$n, c("T1", "T2", "T4"))
s <- multinma::thrombolytics; nets$thrombolytics <- bin("thrombolytics", "multinma::thrombolytics", sprintf("%03d", s$studyn), s$trtc, s$r, s$n, c("T1", "T2"))
s <- multinma::diabetes;      nets$diabetes <- bin("diabetes", "multinma::diabetes", sprintf("%03d", s$studyn), s$trtc, s$r, s$n, c("T1", "T2", "T3"))
s <- multinma::statins;       nets$statins <- bin("statins", "multinma::statins", sprintf("%03d", s$studyn), s$trtc, s$r, s$n, c("T1", "T2"))
s <- nd("Dong2013");       nets$dong2013 <- bin("dong2013", "netmeta::Dong2013", s$id, s$treatment, s$death, s$randomized, c("T1", "T2"))
s <- nd("Gurusamy2011");   nets$gurusamy2011 <- bin("gurusamy2011", "netmeta::Gurusamy2011", s$study, s$treatment, s$death, s$n, c("T1", "T2"))
s <- nd("Baker2009");      nets$baker2009 <- bin("baker2009", "netmeta::Baker2009", s$id, s$treatment, s$exac, s$total, c("T1", "T2"))

# Seeded synthetic bias networks: mixed RCT/NRS, 2- and 3-arm, heterogeneous or not.
syn <- function(id, seed, measure, ntrt, nstud, tau, delta, nthree) {
  set.seed(seed)
  trts <- sprintf("t%d", seq_len(ntrt)); dt <- c(0, sort(rnorm(ntrt - 1, 0.3, 0.3)))
  names(dt) <- trts; rows <- list()
  for (j in seq_len(nstud)) {
    m <- if (j <= nthree) 3L else 2L
    arms <- if (j <= ntrt - 1) {
      if (m == 2) c(trts[1], trts[j + 1]) else c(trts[1], trts[j + 1], trts[1 + (j %% (ntrt - 1)) + 1])
    } else sort(sample(trts, m))
    arms <- sort(unique(arms)); m <- length(arms)
    nrs <- j %% 3 == 0
    re <- rnorm(m, 0, tau / sqrt(2)); re[1] <- 0
    eff <- dt[arms] - dt[arms[1]] + re + c(0, rep(if (nrs) delta else 0, m - 1))
    mu <- rnorm(1, if (measure == "binary") -0.6 else 2, 0.4)
    n <- sample(60:300, m, replace = TRUE)
    for (i in seq_len(m)) {
      if (measure == "continuous") {
        se <- 2 / sqrt(n[i]); val <- rnorm(1, mu + eff[i], se)
        rows[[length(rows) + 1]] <- data.frame(study = sprintf("%03d", j), trt = arms[i], n = n[i], value = R6(val), se = R6(se), design = if (nrs) "nrs" else "rct")
      } else {
        val <- rbinom(1, n[i], plogis(mu + eff[i]))
        rows[[length(rows) + 1]] <- data.frame(study = sprintf("%03d", j), trt = arms[i], n = n[i], value = val, se = NA_real_, design = if (nrs) "nrs" else "rct")
      }
    }
  }
  make_net(id, "synthetic", "seeded generator in R/build_corpus.R", measure, do.call(rbind, rows), c("T1", "T2", "T3", "T4"), as.integer(seed))
}
grid <- list(list("syn1", 6501, "continuous", 4, 12, 0, 0.3, 0), list("syn2", 6502, "continuous", 4, 12, 0.2, 0.3, 2),
             list("syn3", 6503, "continuous", 5, 15, 0.1, -0.2, 3), list("syn4", 6504, "continuous", 5, 15, 0.3, 0.5, 2),
             list("syn5", 6505, "binary", 4, 12, 0, 0.3, 0), list("syn6", 6506, "binary", 4, 12, 0.2, 0.3, 2),
             list("syn7", 6507, "binary", 5, 15, 0.1, -0.2, 3), list("syn8", 6508, "binary", 5, 15, 0.3, 0.5, 2))
for (g in grid) nets[[g[[1]]]] <- do.call(syn, g)

# ML-NMR networks. Individual records are generated for every arm; for aggregate studies only arm summaries are kept.
ml <- function(id, seed, design_tab, ipd_studies, within_mod, nper, balanced = FALSE) {
  set.seed(seed)
  trts <- sort(unique(unlist(design_tab))); d <- setNames(c(0, 0.5, 1.0, 1.4)[seq_along(trts)], trts)
  b <- setNames(c(0, within_mod, -within_mod / 2, within_mod / 3)[seq_along(trts)], trts)
  gam <- 0.4; studies <- list()
  for (j in seq_along(design_tab)) {
    arms <- sort(design_tab[[j]]); mx <- R6(rnorm(1, 0, 0.8)); mu <- rnorm(1, 3, 0.5); sid <- sprintf("S%03d", j)
    al <- lapply(seq_along(arms), function(i) {
      x <- rnorm(nper, mx, 1); if (balanced) x <- x - mean(x) + mx
      y <- mu + gam * x + d[arms[i]] + b[arms[i]] * x + rnorm(nper, 0, 1.5)
      list(arm_id = sprintf("a%02d", i), trt = arms[i], n = as.integer(nper), x = R6(x), y = unname(R6(y)))
    })
    if (j %in% ipd_studies) {
      studies[[j]] <- list(study_id = sid, design = "rct", ipd = TRUE, arms = al)
    } else {
      studies[[j]] <- list(study_id = sid, design = "rct", ipd = FALSE, arms = lapply(al, function(a) list(
        arm_id = a$arm_id, trt = a$trt, n = a$n, value = R6(mean(a$y)), se = R6(sd(a$y) / sqrt(a$n)), xmean = R6(mean(a$x)), xsd = R6(sd(a$x)))))
    }
  }
  list(id = id, kind = "synthetic", source = "seeded generator in R/build_corpus.R", measure = "continuous", reference = "T01",
       tags = list("T5"), seed = as.integer(seed), covariate = "x", true = list(d = as.list(d), b = as.list(b), gamma = gam), studies = studies)
}
A <- "T01"; B <- "T02"; C <- "T03"; D <- "T04"
tab6 <- list(c(A, B), c(A, B), c(A, C), c(A, C), c(B, C), c(B, C))
tab8 <- list(c(A, B), c(A, C), c(A, D), c(B, C), c(B, D), c(C, D), c(A, B), c(A, C))
nets$ml1 <- ml("ml1", 6601, tab6, 1:3, 0.5, 120)
nets$ml2 <- ml("ml2", 6602, tab6, c(1, 3, 5), 1.0, 200)
nets$ml3 <- ml("ml3", 6603, tab8, 1:4, 0.5, 120)
nets$ag1 <- ml("ag1", 6611, tab6, integer(0), 0.5, 120)
nets$ag2 <- ml("ag2", 6612, tab8, integer(0), 1.0, 200)
nets$ag3 <- ml("ag3", 6613, tab8, integer(0), 0.5, 120, balanced = TRUE)
write_json(nets, "corpus/networks.json", auto_unbox = TRUE, digits = NA, pretty = FALSE, null = "null")
cat("corpus networks:", length(nets), "\n")
