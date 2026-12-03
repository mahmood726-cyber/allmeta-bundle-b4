# P70 POST HOC root causes (PREREG A5; never gated). Usage: Rscript --vanilla R/root_causes.R <3.6-1|3.7-0> > results/root_causes_<version>.txt
ver <- commandArgs(trailingOnly = TRUE); if (!length(ver)) ver <- "3.6-1"
source("R/common.R"); load_netmeta(ver); tool <- load_tool(); man <- read_manifest()
e <- man[[1]]; x <- suppressWarnings(build_network(e)); cat(e$id, "\n")
w <- NULL; r <- withCallingHandlers(tool$run_global_inconsistency_test(x, 0.025), warning = function(z) { w <<- conditionMessage(z); invokeRestart("muffleWarning") })
cat("stage1 warning:", w, "\n"); str(r)
cat("df.inconsistency:", is.null(x$df.inconsistency), " df.Q.inconsistency:", x$df.Q.inconsistency, "\n")
ns <- netmeta::netsplit(x); cat("rownames(netsplit):", is.null(rownames(ns)), "\n")
direct_idx <- 1; print(tryCatch(x[direct_idx, ], error = function(e) conditionMessage(e)))
print(tryCatch(tool$get_all_comparisons(x), error = function(e) conditionMessage(e)))
ref <- read.csv(paste0("expected/ref_N_", ver, ".csv")); pb <- ref[ref$quantity == "p_between", ]
cat("networks with netmeta between-designs p < 0.025:", sum(pb$value < 0.025), "of", nrow(pb), "; < 0.05:", sum(pb$value < 0.05), "\n")
cat("C delta 0.6:", sum(pb$value < 0.025 & grepl("_d06_", pb$network)), "of", sum(grepl("_d06_", pb$network)), "; C delta 0:", sum(pb$value < 0.025 & grepl("_d0_", pb$network)), "of", sum(grepl("_d0_", pb$network)), "; R:", sum(pb$value < 0.025 & !grepl("^C_", pb$network)), "of", sum(!grepl("^C_", pb$network)), "\n")
cat("--- print() of local_global_hybrid(x) with default arguments, Senn2013 ---
")
e2 <- Filter(function(z) z$id == "Senn2013", man)[[1]]; x2 <- suppressWarnings(build_network(e2))
res <- suppressWarnings(tool$local_global_hybrid(x2))
cat("(the package registers print.hybrid_inconsistency as an S3 method; it is called directly here because the files are sourced, not installed)
")
tool$print.hybrid_inconsistency(res)
