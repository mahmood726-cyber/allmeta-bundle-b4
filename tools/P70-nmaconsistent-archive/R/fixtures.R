# P70 fixtures: grid C (32 constructed networks) + manifest of real netmeta data sets (PREREG 3, amendment A1).
# Usage: Rscript --vanilla R/fixtures.R [outdir]   (default fixtures/)
source("R/common.R")
args <- commandArgs(trailingOnly = TRUE)
outdir <- if (length(args) >= 1) args[1] else "fixtures"
dir.create(outdir, showWarnings = FALSE, recursive = TRUE)

topologies <- list(
  tri = list(c("A","B"), c("B","C"), c("A","C")),
  sqd = list(c("A","B"), c("B","C"), c("C","D"), c("A","D"), c("A","C")),
  k4  = list(c("A","B"), c("A","C"), c("A","D"), c("B","C"), c("B","D"), c("C","D")),
  bow = list(c("A","B"), c("B","C"), c("A","C"), c("A","D"), c("D","E"), c("A","E")))
d_true <- c(A = 0, B = 0.3, C = 0.6, D = 0.2, E = -0.1)

manifest <- list()
for (seed in 1:2) {
  idx <- 0L
  for (topo in names(topologies)) for (ma in c("none", "one")) for (delta in c(0, 0.6)) {
    idx <- idx + 1L
    set.seed(SEED0 + 100L * seed + idx)
    id <- sprintf("C_%s_%s_d%s_s%d", topo, ma, if (delta == 0) "0" else "06", seed)
    rows <- list(); s <- 0L
    for (e in topologies[[topo]]) for (rep in 1:2) {
      s <- s + 1L
      se <- 0.15 + 0.25 * runif(1)
      shift <- if (identical(e, c("B","C"))) delta else 0
      te <- d_true[[e[1]]] - d_true[[e[2]]] + shift + se * rnorm(1)
      rows[[length(rows) + 1]] <- data.frame(studlab = sprintf("S%02d", s), kind = "contrast", treat1 = e[1], treat2 = e[2],
        TE = te, seTE = se, treat = NA, mean = NA, sd = NA, n = NA, stringsAsFactors = FALSE)
    }
    if (ma == "one") {
      s <- s + 1L
      for (t in c("A","B","C")) {
        se_arm <- (0.15 + 0.25 * runif(1)) / sqrt(2)
        m <- d_true[[t]] + se_arm * rnorm(1)
        rows[[length(rows) + 1]] <- data.frame(studlab = sprintf("S%02d", s), kind = "arm", treat1 = NA, treat2 = NA,
          TE = NA, seTE = NA, treat = t, mean = m, sd = se_arm * sqrt(50), n = 50, stringsAsFactors = FALSE)
      }
    }
    df <- do.call(rbind, rows)
    for (col in c("TE","seTE","mean","sd","n")) df[[col]] <- ifelse(is.na(df[[col]]), NA, sprintf("%.17g", df[[col]]))
    write.csv(df, file.path(outdir, paste0(id, ".csv")), row.names = FALSE, quote = c(1, 2, 3, 4, 7), na = "")
    manifest[[length(manifest) + 1]] <- list(id = id, kind = "C", topology = topo, multiarm = ma, delta = delta, seed = seed)
  }
}
for (ds in c("Senn2013","smokingcessation","parkinson","Franchini2012","Stowe2010","Woods2010","Baker2009",
             "Dogliotti2014","Dong2013","Gurusamy2011","Linde2015","Linde2016","dietaryfat"))
  manifest[[length(manifest) + 1]] <- list(id = ds, kind = "R", source = "netmeta data set (regenerated from the package, not redistributed)")
writeLines(jsonlite::toJSON(manifest, auto_unbox = TRUE, pretty = TRUE, digits = NA), file.path(outdir, "manifest.json"), useBytes = TRUE)
cat("fixtures:", length(manifest), "entries (C", sum(sapply(manifest, `[[`, "kind") == "C"), ", R",
    sum(sapply(manifest, `[[`, "kind") == "R"), ") ->", outdir, "\n")
