# Worked example (real data, CC BY): Woods, Hawkins & Scott 2010, BMC Med Res Methodol 10:54 (PMC2906500), Table 1 mortality
# counts, typed from the article (licence: Creative Commons Attribution License, read on the PMC article page 2026-11-03).
# Rscript --no-environ R/worked_example.R -> results/worked_example.json
source("R/common.R"); check_versions(); suppressPackageStartupMessages({ library(jsonlite); library(meta); library(netmeta) })
arms <- data.frame(study = c("Boyd 1997", "Boyd 1997", rep("Calverly 2003", 4), "Celli 2003", "Celli 2003"),
                   treat = c("Salmeterol", "Placebo", "Fluticasone", "Salmeterol", "SFC", "Placebo", "Salmeterol", "Placebo"),
                   r = c(1, 1, 4, 3, 2, 7, 1, 2), n = c(229, 227, 374, 372, 358, 361, 554, 270), stringsAsFactors = FALSE)
pw <- pairwise(treat = treat, event = r, n = n, studlab = study, data = arms, sm = "OR")
nm <- netmeta(pw, common = TRUE, random = FALSE)
repo <- read.csv("corpus/real/Woods2010.csv", stringsAsFactors = FALSE)
key <- function(s, a, b) paste(sub(" .*", "", s), pmin(a, b), pmax(a, b))
sgn <- function(a, b) ifelse(a < b, 1, -1)
mine <- setNames(pw$TE * sgn(pw$treat1, pw$treat2), key(pw$studlab, pw$treat1, pw$treat2))
theirs <- setNames(repo$effect * sgn(repo$treat1, repo$treat2), key(repo$study, repo$treat1, repo$treat2))
dev <- max(abs(mine[names(theirs)] - theirs))
capO <- fromJSON("captured/original-scopeA.json", simplifyVector = FALSE); capF <- fromJSON("captured/fixed-scopeA.json", simplifyVector = FALSE)
corpus <- fromJSON("corpus/corpus.json", simplifyVector = FALSE)
id <- corpus$networks[[which(sapply(corpus$networks, function(x) identical(x$dataset, "Woods2010")))]]$id
out <- list(source = "Woods et al. 2010 BMC Med Res Methodol 10:54, Table 1 (CC BY)", corpus_id = id,
            repo_csv_rows = nrow(repo), pairwise_rows = nrow(pw), max_abs_dev_repo_csv_vs_article_counts = dev,
            netmeta_Q_common = nm$Q, netmeta_df = nm$df.Q, n_multiarm_studies = sum(nm$narms > 2),
            app_original_gii = capO$networks[[id]]$gii$value,
            app_fixed = if (isTRUE(capF$networks[[id]]$gii$ok)) capF$networks[[id]]$gii$value else capF$networks[[id]]$gii$error)
writeLines(toJSON(out, auto_unbox = TRUE, digits = NA, pretty = TRUE), "results/worked_example.json"); str(out)
