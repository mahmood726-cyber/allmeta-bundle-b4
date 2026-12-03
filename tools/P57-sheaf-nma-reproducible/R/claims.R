# Claim check C1 (PREREG): the draft states the design-by-treatment test did not reject (p >= 0.05) in any of the 13 NMAs.
# Compared with netmeta 3.7-0 decomp.design between-designs p (common and random effects) on the same rows.
# Rscript --no-environ R/claims.R  -> results/claims_C1.csv, results/claims_C1.json
source("R/common.R"); check_versions(); suppressPackageStartupMessages(library(jsonlite))
corpus <- fromJSON("corpus/corpus.json", simplifyVector = FALSE); ref <- fromJSON("refs/oracle.json", simplifyVector = FALSE)
capA <- fromJSON("captured/original-scopeA.json", simplifyVector = FALSE)
nn <- function(x) if (is.null(x)) NA_real_ else as.numeric(x)
rows <- do.call(rbind, lapply(corpus$networks, function(n) { if (n$kind != "real") return(NULL); R <- ref[[n$id]]; A <- capA$networks[[n$id]]
  data.frame(id = n$id, dataset = n$dataset, netmeta_refused = isTRUE(R$refused), n_multiarm = nn(R$n_multiarm),
    Q_between = nn(R$Q_between), df_between = nn(R$df_between), p_common = nn(R$p_between), p_random = nn(R$p_between_random),
    app_dbt_chi2 = nn(A$dbt$value$chi2), app_dbt_df = nn(A$dbt$value$df), app_dbt_p = nn(A$dbt$value$p_value),
    app_gii = nn(A$gii$value), netmeta_Q_total = nn(R$Q), stringsAsFactors = FALSE) }))
write.csv(rows, "results/claims_C1.csv", row.names = FALSE)
s <- list(n_real = nrow(rows), netmeta_refused = sum(rows$netmeta_refused),
          app_dbt_nonrejecting = sum(rows$app_dbt_p >= 0.05, na.rm = TRUE),
          netmeta_common_rejecting = sum(rows$p_common < 0.05, na.rm = TRUE), netmeta_common_rejecting_ids = rows$dataset[which(rows$p_common < 0.05)],
          netmeta_random_rejecting = sum(rows$p_random < 0.05, na.rm = TRUE), netmeta_random_rejecting_ids = rows$dataset[which(rows$p_random < 0.05)],
          with_multiarm = sum(rows$n_multiarm > 0, na.rm = TRUE),
          identical_data = "Franchini2012 and parkinson contain the same 9 contrasts (labels differ)")
writeLines(toJSON(s, auto_unbox = TRUE, pretty = TRUE), "results/claims_C1.json"); print(rows[, c(2, 4:10)]); str(s)
