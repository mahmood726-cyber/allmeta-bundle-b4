# Localisation counts (PREREG L1/L2).  Rscript --no-environ R/localisation.R results/loc/loc_networks.json results/loc
# Per network: is the planted edge the unique maximum of the app's |r_e|, of netsplit |z| (common), of -log p (random)?
# Also checks the leverage identity |r_e|/sqrt(1-prop.direct) = |z_common| on every comparison (reported, not gate).
source("R/common.R"); check_versions()
suppressPackageStartupMessages({ library(jsonlite); library(netmeta) })
a <- commandArgs(TRUE); nets <- fromJSON(a[1], simplifyVector = FALSE); out_dir <- a[2]
dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)
argmax_unique <- function(v) { o <- order(-v); if (length(v) > 1 && abs(v[o[1]] - v[o[2]]) <= 1e-12 * max(1, abs(v[o[1]]))) NA else o[1] }
res <- vector("list", length(nets)); idmax <- 0
t0 <- Sys.time()
for (i in seq_along(nets)) {
  if (i %% 50 == 0) { cat(sprintf("%d/%d networks, %.0f s
", i, length(nets), as.numeric(difftime(Sys.time(), t0, units = "secs")))); flush.console() }
  n <- nets[[i]]; e <- n$edges
  d <- data.frame(studlab = sprintf("E%02d", seq_along(e) - 1), treat1 = sapply(e, `[[`, "treat1"), treat2 = sapply(e, `[[`, "treat2"),
                  TE = sapply(e, `[[`, "effect"), seTE = sapply(e, `[[`, "se"), stringsAsFactors = FALSE)
  nm <- suppressWarnings(netmeta(TE, seTE, treat1, treat2, studlab, data = d, sm = "MD", common = TRUE, random = TRUE, sep.trts = "\t"))
  ns <- netsplit(nm)
  key <- function(a, b) paste(pmin(a, b), pmax(a, b), sep = "\t")
  parts <- strsplit(as.character(ns$compare.common$comparison), "\t", fixed = TRUE)
  ck <- key(sapply(parts, `[`, 1), sapply(parts, `[`, 2))
  mk <- match(key(d$treat1, d$treat2), ck)
  zc <- abs(ns$compare.common$z[mk]); pr <- ns$compare.random$p[mk]; pc <- unlist(ns$prop.common)[mk]
  ar <- abs(unlist(n$app_resid)); pl <- n$planted + 1
  ident <- abs(ar / sqrt(1 - pc) - zc); idmax <- max(idmax, ident / pmax(1, zc), na.rm = TRUE)
  top_app <- argmax_unique(ar); top_z <- argmax_unique(zc); top_pr <- argmax_unique(-log(pr))
  res[[i]] <- data.frame(design = n$design, n_treat = n$n_treat, tau = n$tau, seed = n$seed, planted = pl,
    app_top = top_app, z_top = top_z, prand_top = top_pr, app_hit = isTRUE(top_app == pl), z_hit = isTRUE(top_z == pl),
    prand_hit = isTRUE(top_pr == pl), app_tie = is.na(top_app), z_tie = is.na(top_z), same_app_z = isTRUE(top_app == top_z),
    planted_z_p05 = isTRUE(ns$compare.common$p[mk][pl] < 0.05), planted_app_flag = ar[pl] >= 2.6912, tau2 = nm$tau2)
}
per <- do.call(rbind, res)
write.csv(per, file.path(out_dir, "loc_per_network.csv"), row.names = FALSE)
agg <- aggregate(cbind(networks = 1, app_hit, z_hit, prand_hit, app_tie, z_tie, same_app_z, planted_z_p05, planted_app_flag) ~ design + n_treat + tau,
                 data = transform(per, app_hit = as.integer(app_hit), z_hit = as.integer(z_hit), prand_hit = as.integer(prand_hit),
                                  app_tie = as.integer(app_tie), z_tie = as.integer(z_tie), same_app_z = as.integer(same_app_z),
                                  planted_z_p05 = as.integer(planted_z_p05), planted_app_flag = as.integer(planted_app_flag)), FUN = sum)
write.csv(agg, file.path(out_dir, "loc_counts.csv"), row.names = FALSE)
tot <- aggregate(cbind(networks, app_hit, z_hit, prand_hit, app_tie, z_tie, same_app_z, planted_z_p05, planted_app_flag) ~ design, data = agg, FUN = sum)
write.csv(tot, file.path(out_dir, "loc_totals.csv"), row.names = FALSE)
writeLines(toJSON(list(identity_max_rel_dev = idmax, totals = tot), auto_unbox = TRUE, digits = NA, pretty = TRUE), file.path(out_dir, "loc_summary.json"))
print(tot); cat("leverage identity max relative deviation:", format(idmax, digits = 3), "\n")
