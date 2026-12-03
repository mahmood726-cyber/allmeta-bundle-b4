# Builds corpus/corpus.json (PREREG "Corpus"). Run from the archive root:  Rscript --no-environ R/build_corpus.R
source("R/common.R")
check_versions()
set.seed(5801)
clean <- function(s) trimws(gsub("[,\t;=:#]", " ", as.character(s)))
getnm <- function(n) { e <- new.env(); data(list = n, package = "netmeta", envir = e); e[[n]] }
q7 <- function(x, p) unname(quantile(x, p, type = 7))

## ---------------- Tier A1 (AT) ----------------
at_sets <- list()
add_at <- function(id, src, yi, vi, x, lab, synthetic = FALSE) {
  ok <- is.finite(yi) & is.finite(vi) & vi > 0 & is.finite(x)
  at_sets[[id]] <<- list(id = id, source = src, synthetic = synthetic,
    rows = lapply(which(ok), function(i) list(label = clean(lab[i]), est = yi[i], se = sqrt(vi[i]), x = x[i])))
}
d <- escalc("RR", ai = tpos, bi = tneg, ci = cpos, di = cneg, data = dat.bcg)
add_at("bcg_ablat", "metadat::dat.bcg, logRR ~ ablat", d$yi, d$vi, d$ablat, d$author)
add_at("bcg_year", "metadat::dat.bcg, logRR ~ year", d$yi, d$vi, d$year, d$author)
d <- dat.raudenbush1985; add_at("raudenbush_weeks", "metadat::dat.raudenbush1985, SMD ~ weeks", d$yi, d$vi, d$weeks, d$author)
d <- dat.bangertdrowns2004; add_at("bangert_length", "metadat::dat.bangertdrowns2004, SMD ~ length", d$yi, d$vi, d$length, d$author)
d <- dat.konstantopoulos2011; add_at("konst_year", "metadat::dat.konstantopoulos2011, SMD ~ year", d$yi, d$vi, d$year, paste(d$district, d$school))
d <- dat.hackshaw1998; add_at("hackshaw_year", "metadat::dat.hackshaw1998, logOR ~ year", d$yi, d$vi, d$year, d$author)
d <- escalc("ZCOR", ri = ri, ni = ni, data = dat.molloy2014); add_at("molloy_age", "metadat::dat.molloy2014, ZCOR ~ meanage", d$yi, d$vi, d$meanage, d$authors)
d <- escalc("ZCOR", ri = ri, ni = ni, data = dat.crede2010); add_at("crede_year", "metadat::dat.crede2010, ZCOR ~ year", d$yi, d$vi, d$year, d$studyid)
d <- escalc("RR", ai = ai, n1i = n1i, ci = ci, n2i = n2i, data = dat.anand1999); add_at("anand_year", "metadat::dat.anand1999, logRR ~ year", d$yi, d$vi, d$year, d$study)
d <- escalc("RR", ai = x.a, n1i = n.a, ci = x.p, n2i = n.p, data = dat.dorn2007); add_at("dorn_year", "metadat::dat.dorn2007, logRR ~ year", d$yi, d$vi, d$year, d$study)
d <- dat.baskerville2012; add_at("baskerville_duration", "metadat::dat.baskerville2012, SMD ~ duration", d$smd, d$se^2, d$duration, d$author)

at_cfg <- list()
for (s in at_sets) {
  x <- sapply(s$rows, `[[`, "x"); rg <- max(x) - min(x)
  tg <- c(q0 = q7(x, 0), q25 = q7(x, .25), q50 = q7(x, .5), q75 = q7(x, .75), q100 = q7(x, 1),
          below = min(x) - rg / 2, above = max(x) + rg / 2)
  for (t in names(tg)) at_cfg[[length(at_cfg) + 1]] <- list(id = paste0(s$id, "@", t), set = s$id, source = s$source,
    synthetic = FALSE, kind = "data", rows = s$rows, target = tg[[t]])
}
bcg <- at_sets$bcg_ablat$rows
probe <- function(id, rows, target, kind, note) list(id = id, set = id, source = note, synthetic = TRUE, kind = kind, rows = rows, target = target)
at_cfg[[length(at_cfg) + 1]] <- probe("probe_k3", bcg[1:3], 30, "data", "first 3 rows of dat.bcg (df = 1)")
at_cfg[[length(at_cfg) + 1]] <- probe("probe_k2", bcg[1:2], 30, "refuse", "2 rows (must refuse)")
cst <- lapply(bcg[1:5], function(r) { r$x <- 30; r })
at_cfg[[length(at_cfg) + 1]] <- probe("probe_constx", cst, 30, "refuse", "constant modifier (must refuse)")
se0 <- bcg; se0[[1]]$se <- 0
at_cfg[[length(at_cfg) + 1]] <- probe("probe_se0", se0, 30, "data", "dat.bcg with SE = 0 in row 1 (row dropped)")
xh <- seq(10, 60, length.out = 6)
hom <- lapply(1:6, function(i) list(label = paste0("H", i), est = 0.1 + 0.02 * xh[i] + rnorm(1, 0, 0.01), se = 0.2, x = xh[i]))
at_cfg[[length(at_cfg) + 1]] <- probe("probe_homog", hom, 45, "data", "synthetic homogeneous set (tau2 = 0)")
xb <- 2000 + sort(runif(9, 0, 25))
big <- lapply(1:9, function(i) list(label = paste0("B", i), est = -0.3 + 0.02 * (xb[i] - 2010) + rnorm(1, 0, 0.15), se = runif(1, 0.08, 0.3), x = xb[i]))
at_cfg[[length(at_cfg) + 1]] <- probe("probe_bigx", big, 2030, "data", "synthetic, modifier values ~ 2000")

## ---------------- Tier A2 (TN) ----------------
largest_component <- function(t1, t2) {
  trts <- unique(c(t1, t2)); comp <- setNames(seq_along(trts), trts)
  repeat { ch <- FALSE
    for (i in seq_along(t1)) { a <- comp[[t1[i]]]; b <- comp[[t2[i]]]; if (a != b) { m <- min(a, b); comp[comp == max(a, b)] <- m; ch <- TRUE } }
    if (!ch) break }
  tab <- table(comp); keep <- as.integer(names(tab)[which.max(tab)])
  comp[t1] == keep
}
make_net <- function(id, src, TE, seTE, t1, t2, stud, covs, ref, cov_synth) {
  ok <- is.finite(TE) & is.finite(seTE) & seTE > 0
  TE <- TE[ok]; seTE <- seTE[ok]; t1 <- clean(t1[ok]); t2 <- clean(t2[ok]); stud <- clean(stud[ok]); covs <- covs[ok, , drop = FALSE]
  two <- stud %in% names(which(table(stud) == 1))
  TE <- TE[two]; seTE <- seTE[two]; t1 <- t1[two]; t2 <- t2[two]; stud <- stud[two]; covs <- covs[two, , drop = FALSE]
  keep <- largest_component(t1, t2)
  TE <- TE[keep]; seTE <- seTE[keep]; t1 <- t1[keep]; t2 <- t2[keep]; stud <- stud[keep]; covs <- covs[keep, , drop = FALSE]
  # netmeta TE = treat1 vs treat2; page effect = trtB vs trtA  ->  trtA = treat2, trtB = treat1
  list(id = id, source = src, synthetic_covariates = cov_synth, ref = clean(ref),
       rows = lapply(seq_along(TE), function(i) list(study = stud[i], trtA = t2[i], trtB = t1[i], yi = TE[i], sei = seTE[i])),
       covnames = names(covs),
       cov = lapply(seq_along(TE), function(i) c(list(study = stud[i]), as.list(covs[i, , drop = FALSE]))))
}
nets <- list()
S <- getnm("Senn2013")
yr <- as.numeric(regmatches(S$studlab, regexpr("[0-9]{4}", S$studlab)))
sevS <- setNames(round(rnorm(length(unique(S$studlab)), 8, 1), 2), unique(S$studlab))
nets$N1 <- make_net("N1_senn", "netmeta::Senn2013 (MD), Willms1999 removed", S$TE, S$seTE, S$treat1, S$treat2, S$studlab,
  data.frame(year = yr, sev = unname(sevS[S$studlab])), "plac", c("sev"))
B <- getnm("Baker2009")
pB <- suppressWarnings(pairwise(treat = treatment, event = exac, n = total, studlab = study, data = B, sm = "OR"))
yB <- B$year[match(pB$studlab, B$study)]
nets$N2 <- make_net("N2_baker", "netmeta::Baker2009 (logOR), two-arm studies", pB$TE, pB$seTE, pB$treat1, pB$treat2, pB$studlab,
  data.frame(year = yB), "Placebo", character(0))
D <- getnm("Dong2013")
pD <- suppressWarnings(pairwise(treat = treatment, event = death, n = randomized, studlab = id, data = D, sm = "OR"))
aD <- setNames(round(rnorm(length(unique(pD$studlab)), 65, 6), 1), unique(pD$studlab))
nets$N3 <- make_net("N3_dong", "netmeta::Dong2013 (logOR), two-arm studies", pD$TE, pD$seTE, pD$treat1, pD$treat2, paste0("Dong", pD$studlab),
  data.frame(age = unname(aD[as.character(pD$studlab)])), "Placebo", c("age"))
G <- getnm("Dogliotti2014")
pG <- suppressWarnings(pairwise(treat = treatment, event = stroke, n = total, studlab = study, data = G, sm = "OR"))
aG <- setNames(round(rnorm(length(unique(pG$studlab)), 72, 4), 1), unique(pG$studlab))
nets$N4 <- make_net("N4_dogliotti", "netmeta::Dogliotti2014 (logOR), two-arm studies", pG$TE, pG$seTE, pG$treat1, pG$treat2, pG$studlab,
  data.frame(age = unname(aG[as.character(pG$studlab)])), "VKAs", c("age"))
pairs5 <- rbind(c("A","B"), c("A","B"), c("A","C"), c("B","C"), c("A","D"), c("C","D"), c("B","D"), c("A","C"))
d5 <- c(B = 0.3, C = 0.5, D = 0.2); d5["A"] <- 0
x1 <- round(rnorm(8, 50, 8), 1); x2 <- round(runif(8, 0.2, 0.8), 3)
se5 <- round(runif(8, 0.1, 0.3), 3)
te5 <- sapply(1:8, function(i) d5[[pairs5[i, 1]]] - d5[[pairs5[i, 2]]] + rnorm(1, 0, sqrt(se5[i]^2 + 0.02)))
nets$N5 <- make_net("N5_synth", "synthetic 8-study 4-treatment network", te5, se5, pairs5[, 1], pairs5[, 2], paste0("Z", 1:8),
  data.frame(x1 = x1, x2 = x2), "A", c("x1", "x2"))

for (n in nets) if (!n$ref %in% unlist(lapply(n$rows, function(r) c(r$trtA, r$trtB)))) stop("reference treatment not in network: ", n$id)
covmat <- function(n) do.call(rbind, lapply(n$cov, function(r) unlist(r[n$covnames])))
tn_cfg <- list()
for (n in nets) {
  M <- covmat(n); mu <- colMeans(M); imax <- which.max(M[, 1]); imin <- which.min(M[, 1])
  tg <- list(T0 = mu, T1 = (mu + M[imin, ]) / 2, T2 = (mu + M[imax, ]) / 2, T3 = 0.1 * mu + 0.9 * M[imax, ],
             T4 = M[imax, ] + 0.25 * (M[imax, ] - mu))
  for (t in names(tg)) for (hib in if (t %in% c("T0", "T2")) c(TRUE, FALSE) else TRUE) {
    tn_cfg[[length(tn_cfg) + 1]] <- list(id = sprintf("%s@%s%s", n$id, t, if (hib) "" else "-lower"), net = n$id,
      kind = if (t == "T4") "outside" else "inside", rows = n$rows, cov = n$cov, covnames = n$covnames,
      target = as.list(setNames(unname(tg[[t]]), n$covnames)), ref = n$ref, higher = hib)
  }
}
# probes
Sall <- S
mrows <- lapply(seq_len(nrow(Sall)), function(i) list(study = clean(Sall$studlab[i]), trtA = clean(Sall$treat2[i]), trtB = clean(Sall$treat1[i]), yi = Sall$TE[i], sei = Sall$seTE[i]))
mcov <- lapply(unique(clean(Sall$studlab)), function(s) { j <- match(s, clean(Sall$studlab)); list(study = s, year = yr[j], sev = unname(sevS[Sall$studlab[j]])) })
Mm <- do.call(rbind, lapply(mcov, function(r) c(r$year, r$sev))); mum <- colMeans(Mm); im <- which.max(Mm[, 1])
tn_cfg[[length(tn_cfg) + 1]] <- list(id = "probe_multiarm", net = "N1_senn_all", kind = "multiarm", rows = mrows, cov = mcov,
  covnames = c("year", "sev"), target = list(year = (mum[1] + Mm[im, 1]) / 2, sev = (mum[2] + Mm[im, 2]) / 2), ref = "plac", higher = TRUE)
drows <- list(list(study = "D1", trtA = "A", trtB = "B", yi = 0.2, sei = 0.1), list(study = "D2", trtA = "A", trtB = "B", yi = 0.3, sei = 0.12),
              list(study = "D3", trtA = "C", trtB = "D", yi = 0.1, sei = 0.1), list(study = "D4", trtA = "C", trtB = "D", yi = 0.25, sei = 0.11))
dcov <- lapply(1:4, function(i) list(study = paste0("D", i), age = c(50, 60, 55, 65)[i]))
tn_cfg[[length(tn_cfg) + 1]] <- list(id = "probe_disconnected", net = "synthetic", kind = "refuse", rows = drows, cov = dcov, covnames = "age", target = list(age = 57), ref = "A", higher = TRUE)
n5 <- nets$N5
tn_cfg[[length(tn_cfg) + 1]] <- list(id = "probe_badname", net = n5$id, kind = "refuse", rows = n5$rows, cov = n5$cov, covnames = n5$covnames, target = list(bmi = 30), ref = "A", higher = TRUE)
tn_cfg[[length(tn_cfg) + 1]] <- list(id = "probe_onestudy", net = n5$id, kind = "refuse", rows = n5$rows[1], cov = n5$cov[1], covnames = n5$covnames, target = list(x1 = n5$cov[[1]]$x1), ref = "A", higher = TRUE)

## ---------------- Tier A3 (MTE) ----------------
ex_st <- read.csv(file.path("app", "original", "metaTransportEngine", "inst", "extdata", "studies_example.csv"), stringsAsFactors = FALSE)
ex_tg <- read.csv(file.path("app", "original", "metaTransportEngine", "inst", "extdata", "targets_example.csv"), stringsAsFactors = FALSE)
mods4 <- c("mean_age", "female_pct", "baseline_risk", "followup_months")
mte_cfg <- list()
add_mte <- function(id, src, dat, targets, mods, scale, method = "REML", rob = NULL, kind = "data") {
  mte_cfg[[length(mte_cfg) + 1]] <<- list(id = id, source = src, kind = kind, moderators = mods, effect_scale = scale, method = method,
    rob_col = rob, dat = as.list(dat), targets = as.list(targets))
}
for (m in c("REML", "PM", "DL")) add_mte(paste0("E_example_", m), "metaTransportEngine inst/extdata examples", ex_st, ex_tg, mods4, "log_rr", m, "risk_of_bias")
qtargets <- function(dat, mods) {
  tg <- data.frame(label = c("q25", "q50", "q75", "outside"))
  for (m in mods) { x <- dat[[m]]; tg[[m]] <- c(q7(x, .25), q7(x, .5), q7(x, .75), max(x) + (max(x) - min(x)) / 4) }
  tg
}
mk <- function(yi, vi, study, ...) { df <- data.frame(study = clean(study), yi = as.numeric(yi), vi = as.numeric(vi), ..., stringsAsFactors = FALSE); df }
cc <- function(df) df[stats::complete.cases(df), , drop = FALSE]
d <- escalc("RR", ai = tpos, bi = tneg, ci = cpos, di = cneg, data = dat.bcg)
e <- mk(d$yi, d$vi, d$author, ablat = d$ablat); add_mte("E_bcg_ablat", "metadat::dat.bcg logRR ~ ablat", e, qtargets(e, "ablat"), "ablat", "log_rr")
e <- mk(d$yi, d$vi, d$author, ablat = d$ablat, year = d$year); add_mte("E_bcg_ablat_year", "metadat::dat.bcg logRR ~ ablat + year", e, qtargets(e, c("ablat", "year")), c("ablat", "year"), "log_rr")
d <- dat.raudenbush1985; e <- mk(d$yi, d$vi, d$author, weeks = d$weeks); add_mte("E_raudenbush_weeks", "metadat::dat.raudenbush1985 SMD ~ weeks", e, qtargets(e, "weeks"), "weeks", "identity")
d <- dat.konstantopoulos2011; e <- mk(d$yi, d$vi, paste(d$district, d$school), year = d$year); add_mte("E_konst_year", "metadat::dat.konstantopoulos2011 SMD ~ year", e, qtargets(e, "year"), "year", "identity")
d <- dat.hackshaw1998; e <- mk(d$yi, d$vi, d$author, year = d$year); add_mte("E_hackshaw_year", "metadat::dat.hackshaw1998 logOR ~ year", e, qtargets(e, "year"), "year", "log_or")
d <- escalc("ZCOR", ri = ri, ni = ni, data = dat.molloy2014); e <- cc(mk(d$yi, d$vi, d$authors, meanage = d$meanage)); add_mte("E_molloy_age", "metadat::dat.molloy2014 ZCOR ~ meanage", e, qtargets(e, "meanage"), "meanage", "identity")
d <- dat.bangertdrowns2004; eNA <- mk(d$yi, d$vi, paste(d$id, d$author), length = d$length, grade = d$grade)
e <- cc(eNA); add_mte("E_bangert_length_grade", "metadat::dat.bangertdrowns2004 SMD ~ length + grade (complete cases)", e, qtargets(e, c("length", "grade")), c("length", "grade"), "identity")
add_mte("probe_NA_moderators", "metadat::dat.bangertdrowns2004 with missing moderator values left in", eNA, qtargets(e, c("length", "grade")), c("length", "grade"), "identity", kind = "na")

corpus <- list(built = "R/build_corpus.R seed 5801", at = at_cfg, tn = tn_cfg, mte = mte_cfg)
dir.create("corpus", showWarnings = FALSE)
write_json17(corpus, "corpus/corpus.json")
back <- read_json1("corpus/corpus.json")
rt <- identical(unlist(back$at[[1]]$rows), unlist(lapply(corpus$at[[1]]$rows, function(r) r)))
num_rt <- all(sapply(seq_along(corpus$tn), function(i) identical(as.numeric(sapply(back$tn[[i]]$rows, `[[`, "yi")), as.numeric(sapply(corpus$tn[[i]]$rows, `[[`, "yi")))))
cat(sprintf("corpus: AT %d configurations, TN %d, MTE %d; JSON numeric round trip: %s\n", length(at_cfg), length(tn_cfg), length(mte_cfg),
            if (num_rt) "exact" else "NOT EXACT"))
for (n in nets) cat(sprintf("  %s: %d contrasts, %d treatments\n", n$id, length(n$rows), length(unique(c(sapply(n$rows, `[[`, "trtA"), sapply(n$rows, `[[`, "trtB"))))))
if (!num_rt) quit(status = 1)
