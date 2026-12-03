# R reference for the POTH validation (paper 23). Writes corpus + reference values as one JSON file.
#   Rscript analysis/make_reference.R <out.json>
# Corpus and quantities are fixed in PREREG.md. Numbers are written with 17 significant digits.
args <- grep("^--lib=", commandArgs(trailingOnly = TRUE), value = TRUE, invert = TRUE)
here <- local({ a <- commandArgs(FALSE); f <- sub("^--file=", "", a[grep("^--file=", a)]); if (length(f)) dirname(normalizePath(f)) else "analysis" })
source(file.path(here, "versions.R"))
ver <- check_versions()
out <- if (length(args)) args[1] else "reference/reference.json"
suppressMessages({ library(netmeta); library(poth); library(jsonlite) })

get_ds <- function(d) { e <- new.env(); data(list = d, package = "netmeta", envir = e); get(d, envir = e) }
# Contrast construction: same mapping as allmeta hub/shared/tests/_nma_parity_gen.R (summary measure each dataset is documented with).
contrasts_of <- function(nm) {
  x <- get_ds(nm)
  switch(nm,
    Baker2009 = list(p = pairwise(treatment, exac, total, studlab = study, data = x, sm = "OR"), sm = "OR"),
    Dogliotti2014 = list(p = pairwise(treatment, stroke, total, studlab = study, data = x, sm = "OR"), sm = "OR"),
    Dong2013 = list(p = pairwise(treatment, death, randomized, studlab = id, data = x, sm = "OR"), sm = "OR"),
    Franchini2012 = , parkinson = list(p = pairwise(list(Treatment1, Treatment2, Treatment3), n = list(n1, n2, n3),
      mean = list(y1, y2, y3), sd = list(sd1, sd2, sd3), studlab = Study, data = x, sm = "MD"), sm = "MD"),
    Gurusamy2011 = list(p = pairwise(treatment, death, n, studlab = study, data = x, sm = "OR"), sm = "OR"),
    Linde2015 = list(p = pairwise(list(treatment1, treatment2, treatment3), event = list(resp1, resp2, resp3),
      n = list(n1, n2, n3), studlab = id, data = x, sm = "OR"), sm = "OR"),
    Linde2016 = list(p = data.frame(studlab = x$id, treat1 = x$treat1, treat2 = x$treat2, TE = x$lnOR, seTE = x$selnOR), sm = "OR"),
    Senn2013 = list(p = data.frame(studlab = x$studlab, treat1 = x$treat1, treat2 = x$treat2, TE = x$TE, seTE = x$seTE), sm = "MD"),
    Stowe2010 = list(p = pairwise(list(t1, t2, t3), n = list(n1, n2, n3), mean = list(y1, y2, y3), sd = list(sd1, sd2, sd3),
      studlab = study, data = x, sm = "MD"), sm = "MD"),
    Woods2010 = list(p = pairwise(treatment, event = r, n = N, studlab = author, data = x, sm = "OR"), sm = "OR"),
    dietaryfat = list(p = pairwise(list(treat1, treat2, treat3), event = list(d1, d2, d3), time = list(years1, years2, years3),
      studlab = ID, data = x, sm = "IRR"), sm = "IRR"),
    smokingcessation = list(p = pairwise(list(treat1, treat2, treat3), event = list(event1, event2, event3),
      n = list(n1, n2, n3), data = x, sm = "OR"), sm = "OR"))
}
DS <- c("Baker2009", "Dogliotti2014", "Dong2013", "Franchini2012", "Gurusamy2011", "Linde2015", "Linde2016", "Senn2013",
        "Stowe2010", "Woods2010", "dietaryfat", "parkinson", "smokingcessation")
POOLED <- c("common", "random"); SV <- c("desirable", "undesirable")

datasets <- list(); configs <- list(); refusals <- list()
for (nm in DS) {
  cs <- contrasts_of(nm); p <- as.data.frame(cs$p); p <- p[is.finite(p$TE) & is.finite(p$seTE), ]
  net <- try(suppressWarnings(netmeta(TE, seTE, treat1, treat2, studlab, data = p, sm = cs$sm, common = TRUE, random = TRUE)), silent = TRUE)
  if (inherits(net, "try-error")) { refusals[[nm]] <- list(dataset = nm, error = substr(as.character(net), 1, 300)); cat(nm, "REFUSED by netmeta\n"); next }
  datasets[[nm]] <- list(dataset = nm, sm = cs$sm, n_contrasts = nrow(p), trts = net$trts,
    contrasts = lapply(seq_len(nrow(p)), function(i) list(studlab = as.character(p$studlab[i]), treat1 = as.character(p$treat1[i]),
      treat2 = as.character(p$treat2[i]), TE = p$TE[i], seTE = p$seTE[i])))
  tr <- net$trts
  for (sv in SV) {
    nr <- netrank(net, small.values = sv)
    for (pl in POOLED) {
      ps <- if (pl == "common") nr$ranking.common[tr] else nr$ranking.random[tr]
      p_nr <- poth(nr, pooled = pl)
      p_nm <- poth(net, pooled = pl, small.values = sv)
      set.seed(23)
      rg <- rankogram(net, nsim = 1000, common = pl == "common", random = pl == "random", small.values = sv)
      rm <- if (pl == "common") rg$ranking.matrix.common else rg$ranking.matrix.random
      rm <- unclass(as.matrix(rm))[tr, , drop = FALSE]
      p_rm <- poth(rm)
      p_rg <- poth(rg, pooled = pl)
      configs[[length(configs) + 1]] <- list(id = paste(nm, pl, sv, sep = "|"), dataset = nm, pooled = pl, small_values = sv,
        trts = tr, n = length(tr),
        pscore = unname(ps), poth_netrank = p_nr$poth,
        netmeta_pscore = unname(p_nm$ranking[tr]), poth_netmeta = p_nm$poth,
        rank_matrix = unname(lapply(seq_len(nrow(rm)), function(i) unname(rm[i, ]))),
        rank_sucra = unname(p_rm$ranking), poth_rank_matrix = p_rm$poth, poth_rankogram = p_rg$poth)
    }
  }
  cat(nm, length(tr), "treatments\n")
}

# ---- edge probes (PREREG E1-E8, worked example W1/W2, off-centre O1, refusal R1) ----
pmat <- function(d, se) { n <- length(d); TE <- outer(d, d, "-"); S <- matrix(se, n, n); diag(S) <- 1; list(TE = TE, se = S) }
probes <- list()
add_vec <- function(id, x, trts = paste0("T", seq_along(x)), note = "", page_scale = 1, typed = NULL) {
  pr <- suppressWarnings(poth(x))
  probes[[length(probes) + 1]] <<- list(id = id, kind = "vector", note = note, trts = trts, n = length(x), values = unname(x),
    page_scale = page_scale, typed = typed, poth = pr$poth, ranking_sum = sum(x))
}
add_te <- function(id, d, se, note = "") {
  m <- pmat(d, se); pr <- poth(m$TE, m$se)
  probes[[length(probes) + 1]] <<- list(id = id, kind = "vector", note = note, trts = paste0("T", seq_along(d)), n = length(d),
    values = unname(pr$ranking), page_scale = 1, poth = pr$poth, ranking_sum = sum(pr$ranking))
}
add_te("E1", c(0, 0.3), 0.2, "two treatments, P-scores from TE/seTE")
add_vec("E2", c(0, 1), note = "two treatments, certain hierarchy")
add_te("E3", c(0, 0.2, 0.2, 0.5), 0.15, "ties: two treatments with identical effects")
add_te("E4", c(0, 0, 0, 0, 0), 0.2, "all-equal scores (every P-score 0.5)")
set.seed(2320); d20 <- rnorm(20, 0, 0.3); se20 <- matrix(runif(400, 0.1, 0.4), 20); se20 <- (se20 + t(se20)) / 2; diag(se20) <- 1
pr20 <- poth(outer(d20, d20, "-"), se20)
probes[[length(probes) + 1]] <- list(id = "E5", kind = "vector", note = "n = 20 treatments", trts = paste0("T", 1:20), n = 20L,
  values = unname(pr20$ranking), page_scale = 1, poth = pr20$poth, ranking_sum = sum(pr20$ranking))
add_vec("E6", c(0.92, 0.74, 0.55, 0.41, 0.23, 0.15), paste("Drug", LETTERS[1:6]), "the page's built-in example")
probes[[length(probes) + 1]] <- list(id = "E7", kind = "vector", note = "E5 typed as percent (x100)", trts = paste0("T", 1:20), n = 20L,
  values = unname(pr20$ranking), page_scale = 100, poth = pr20$poth, ranking_sum = sum(pr20$ranking))
set.seed(2321)
samp <- sapply(1:20, function(j) rnorm(100000, d20[j], 0.2)); colnames(samp) <- paste0("T", 1:20)
pr8 <- poth(samp)
probes[[length(probes) + 1]] <- list(id = "E8", kind = "matrix", note = "n = 20, rank matrix from 100,000 simulated draws (poth mcmc route)",
  trts = paste0("T", 1:20), n = 20L, rank_matrix = unname(lapply(1:20, function(i) unname(pr8$ranking.matrix[i, ]))),
  rank_sucra = unname(pr8$ranking), poth = pr8$poth)
# Worked example: Zhao et al. 2026 (PMC13640276), Table 2 SUCRA (%), copied verbatim.
w_trt <- c("ISDN", "Nitroglycerin", "nitroprusside", "rhBNP", "Urapidil", "placebo")
w1 <- c("68.4", "62.7", "66.2", "36.3", "40.4", "26")
add_vec("W1", as.numeric(w1) / 100, w_trt, "worked example: mortality SUCRA (%), Zhao 2026 Table 2", 100, w1)
w2 <- c("39.6", "92.2", "65.5", "2.7")
add_vec("W2", as.numeric(w2) / 100, c("Nitroglycerin", "nitroprusside", "rhBNP", "Urapidil"),
  "worked example: cardiovascular adverse events SUCRA (%), Zhao 2026 Table 2", 100, w2)
o1 <- c("37.4", "95.6", "52.4", "10.9", "53.8")
add_vec("O1", as.numeric(o1) / 100, c("Nitroglycerin", "nitroprusside", "rhBNP", "Urapidil", "placebo"),
  "off-centre: re-admission SUCRA (%), sum 250.1 (rounded published values), Zhao 2026 Table 2", 100, o1)
r1 <- suppressWarnings(poth(0.7)$poth)

res <- list(generator = "make_reference.R", versions = as.list(ver), datasets = unname(datasets), refusals = unname(refusals),
  configs = configs, probes = probes, notes = list(R1_poth_of_single_value = r1))
dir.create(dirname(out), showWarnings = FALSE, recursive = TRUE)
con <- file(out, "wb")  # binary: LF line ending on every platform
writeLines(toJSON(res, auto_unbox = TRUE, digits = I(17), null = "null", na = "null"), con, sep = "\n", useBytes = TRUE)
close(con)
cat("wrote", out, ":", length(configs), "configurations,", length(probes), "probes,", length(refusals), "refused dataset(s)\n")
