# netmeta reference values for every corpus network -> refs/oracle.json.  Rscript --no-environ R/oracle.R
source("R/common.R"); check_versions()
suppressPackageStartupMessages({ library(jsonlite); library(netmeta) })
corpus <- fromJSON("corpus/corpus.json", simplifyVector = FALSE)
df_of <- function(net) data.frame(studlab = sapply(net$rows, `[[`, "study"), treat1 = sapply(net$rows, `[[`, "treat1"),
  treat2 = sapply(net$rows, `[[`, "treat2"), TE = sapply(net$rows, `[[`, "effect"), seTE = sapply(net$rows, `[[`, "se"),
  stringsAsFactors = FALSE)
pairkey <- function(a, b) ifelse(a < b, paste(a, b, sep = "\r"), paste(b, a, sep = "\r"))
one <- function(net) {
  d <- df_of(net)
  nm <- tryCatch(suppressWarnings(netmeta(TE, seTE, treat1, treat2, studlab, data = d, sm = "MD", common = TRUE,
                                          random = TRUE, sep.trts = "\t")), error = function(e) e)
  if (inherits(nm, "error")) return(list(id = net$id, refused = TRUE, error = conditionMessage(nm)))
  M <- nm$TE.common
  fitted <- M[cbind(d$treat1, d$treat2)]
  dd <- decomp.design(nm)$Q.decomp
  ns <- netsplit(nm)
  cc <- ns$compare.common; cr <- ns$compare.random; pc <- ns$prop.common
  parts <- strsplit(as.character(cc$comparison), "\t", fixed = TRUE)
  t1 <- sapply(parts, `[`, 1); t2 <- sapply(parts, `[`, 2)
  dirTE <- nm$TE.direct.common; dirSE <- nm$seTE.direct.common
  pairs <- unique(pairkey(d$treat1, d$treat2))
  pooled <- lapply(pairs, function(k) { ab <- strsplit(k, "\r", fixed = TRUE)[[1]]; a <- ab[1]; b <- ab[2]
    list(treat1 = a, treat2 = b, resid = (dirTE[a, b] - M[a, b]) / dirSE[a, b]) })
  split <- lapply(seq_len(nrow(cc)), function(i) list(treat1 = t1[i], treat2 = t2[i], z = cc$z[i], p_common = cc$p[i],
    prop_common = if (is.null(pc)) NA else pc[[i]], p_random = cr$p[i]))
  list(id = net$id, refused = FALSE, n_multiarm = sum(nm$narms > 2), Q = nm$Q, df_Q = nm$df.Q,
       Q_within = dd["Within designs", "Q"], Q_between = dd["Between designs", "Q"], df_between = dd["Between designs", "df"],
       p_between = dd["Between designs", "pval"], p_between_random = tryCatch(decomp.design(nm)$Q.inc.random$pval, error = function(e) NA),
       resid_row = as.numeric((d$TE - fitted) / d$seTE), pooled = pooled, netsplit = split)
}
ref <- lapply(corpus$networks, one); names(ref) <- sapply(corpus$networks, `[[`, "id")
dir.create("refs", showWarnings = FALSE)
writeLines(toJSON(ref, digits = NA, auto_unbox = TRUE, pretty = TRUE, na = "null"), "refs/oracle.json", useBytes = TRUE)
cat("oracle:", length(ref), "networks;", sum(sapply(ref, `[[`, "refused")), "refused by netmeta\n")
