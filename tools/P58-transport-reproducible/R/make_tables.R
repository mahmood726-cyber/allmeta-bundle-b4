# Rscript --no-environ R/make_tables.R   (after R/validate.R)
# Failure attribution of the original-source failures, Table 1, and expected/paper_values.json.
source("R/common.R")
ch <- read.csv("results/checks-original.csv", stringsAsFactors = FALSE)
f <- ch[!ch$pass, ]
q <- f$quantity
defect <- ifelse(f$tier == "A1-AT" & q == "slope.p", "D1",
  ifelse(f$tier == "A2-TN" & grepl("pScore|^shifts", q), "D2",
  ifelse(f$tier == "A2-TN" & grepl("multi-arm", q), "D3",
  ifelse(f$tier == "A2-TN" & grepl("^transported\\.(effects|league)", q), "D4",
  ifelse(f$tier == "A3-MTE" & grepl("lci|uci|lpi|upi", q), "D5",
  ifelse(f$tier == "A3-MTE" & q == "r2_meta", "D6",
  ifelse(f$tier == "A3-MTE" & grepl("mahalanobis", q), "D7",
  ifelse(f$tier == "A3-MTE" & q == "refusal", "D8", "UNATTRIBUTED"))))))))
desc <- c(D1 = "AT: local Student-t CDF stopped at 3e-7 with a 6-term log-gamma (slope p-value)",
          D2 = "TN: P-scores used the Abramowitz-Stegun 7.1.26 normal CDF",
          D3 = "TN: multi-arm study fitted as independent contrasts (neither refused nor modelled)",
          D4 = "TN: variance inflation sei/sqrt(w + 1e-12) instead of sei/sqrt(w)",
          D5 = "MTE: 1.96 instead of qnorm(0.975) in CIs and PIs",
          D6 = "MTE: r2_meta not truncated at 0",
          D7 = "MTE: Mahalanobis covariance always ridged (1e-8 x mean variance)",
          D8 = "MTE: duplicate study labels stop fit_transport_engine() (forest-plot factor levels)")
fa <- data.frame(tier = f$tier, config = f$config, quantity = q, app = f$app, ref = f$ref, defect = defect)
write.csv(fa, "results/failure_attribution.csv", row.names = FALSE)
relerr <- with(fa, abs(as.numeric(app) - as.numeric(ref)) / pmax(1, abs(as.numeric(ref))))
byd <- do.call(rbind, lapply(names(desc), function(d) { i <- fa$defect == d
  data.frame(defect = d, description = desc[[d]], failing_checks = sum(i), configurations = length(unique(fa$config[i])),
             max_scaled_error = if (any(i)) suppressWarnings(max(relerr[i], na.rm = TRUE)) else NA) }))
byd$max_scaled_error[!is.finite(byd$max_scaled_error)] <- NA
write.csv(byd, "results/failures_by_defect.csv", row.names = FALSE)
cat(sprintf("original failures: %d; attributed: %d; unattributed: %d\n", nrow(fa), sum(fa$defect != "UNATTRIBUTED"), sum(fa$defect == "UNATTRIBUTED")))
print(byd[, c("defect", "failing_checks", "configurations", "max_scaled_error")])

gc <- fromJSON("results/gate_counts.json", simplifyVector = FALSE)
corpus <- read_json1("corpus/corpus.json")
t1 <- do.call(rbind, lapply(c("A1-AT", "A2-TN", "A3-MTE"), function(t) data.frame(tier = t,
  configurations = c(`A1-AT` = length(corpus$at), `A2-TN` = length(corpus$tn), `A3-MTE` = length(corpus$mte))[[t]],
  original = sprintf("%d/%d", gc$amended_A8$original[[t]]$passed, gc$amended_A8$original[[t]]$total),
  corrected_prereg = sprintf("%d/%d", gc$prereg$fixed[[t]]$passed, gc$prereg$fixed[[t]]$total),
  corrected_amended = sprintf("%d/%d", gc$amended_A8$fixed[[t]]$passed, gc$amended_A8$fixed[[t]]$total))))
write.csv(t1, "results/table1.csv", row.names = FALSE)
print(t1)

ref <- read_json1("refs/oracle.json")
fallback <- names(ref$tn)[sapply(ref$tn, function(x) !is.null(x$transported$reference_source) && x$transported$reference_source != "netmeta")]
pv <- list(
  note = "Every number below is produced by R/validate.R and R/make_tables.R from the files named in 'source'.",
  gate = gc,
  corpus = list(source = "corpus/corpus.json", AT_configurations = length(corpus$at), TN_configurations = length(corpus$tn),
                MTE_configurations = length(corpus$mte), TN_networks = 5L),
  defects = list(source = "results/failures_by_defect.csv", rows = lapply(seq_len(nrow(byd)), function(i) as.list(byd[i, ]))),
  oracle_fallback_configs = list(source = "refs/oracle.json (reference_source)", configs = fallback),
  tier_B_bayesian = "not run: no C++ toolchain on the validation machine (see README)",
  worked_example = "none: no data set with a confirmed CC BY licence and a study-level effect modifier was available (see README)")
dir.create("expected", showWarnings = FALSE)
writeLines(toJSON(pv, auto_unbox = TRUE, pretty = TRUE, digits = I(10), null = "null", na = "null"), "expected/paper_values.json")
cat("expected/paper_values.json written\n")
