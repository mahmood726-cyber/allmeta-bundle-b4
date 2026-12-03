# P70 one descriptive call (PREREG 6, A3), run as its own process so the 120 s limit can be enforced from outside
# (the limit counts from the ".ready" marker, i.e. after R, netmeta and the network are loaded).
# Usage: Rscript --vanilla R/desc_one.R <network id> <method> <outfile>
source("R/common.R")
a <- commandArgs(trailingOnly = TRUE); net <- a[1]; nm <- a[2]; out <- a[3]
load_netmeta("3.6-1"); tool <- load_tool(); man <- read_manifest()
e <- Filter(function(z) z$id == net, man)[[1]]; rds <- file.path(dirname(out), paste0(net, ".rds"))
if (file.exists(rds)) x <- readRDS(rds) else { x <- suppressWarnings(build_network(e)); saveRDS(x, rds) }
num17 <- function(v) if (is.null(v) || length(v) != 1 || !is.numeric(v) || is.na(v)) "NA" else sprintf("%.17g", v)
call <- switch(nm,
  kl_inconsistency = quote(tool$kl_inconsistency(x, n_permutations = 200)),
  sid_inconsistency = quote(tool$sid_inconsistency(x)),
  gnn_inconsistency = quote(tool$gnn_inconsistency(x)),
  contrast_inconsistency = quote(tool$contrast_inconsistency(x, estimation_method = "frequentist")),
  ensemble_nma = quote(tool$ensemble_nma(x, n_bootstrap = 50)))
writeLines(c(Sys.getpid(), format(Sys.time(), "%s")), paste0(out, ".ready"))
set.seed(SEED0)
r <- tryCatch(list(status = "ok", v = quiet(eval(call)), m = ""), error = function(err) list(status = "error", v = NULL, m = gsub("[\r\n]+", " ", conditionMessage(err))))
v <- r$v; s <- ""
if (r$status == "ok") s <- switch(nm,
  kl_inconsistency = sprintf("loops tested %s, flagged %d", num17(v$n_loops_tested), length(v$flagged_loops)),
  sid_inconsistency = sprintf("modes %s, flagged edges %d", num17(v$n_modes), length(v$flagged_edges)),
  gnn_inconsistency = paste(names(v), collapse = ";"),
  contrast_inconsistency = sprintf("flagged contrasts %d", length(v$flagged_contrasts)),
  ensemble_nma = sprintf("ICS>0 pairs %s; methods with error: %s", num17(sum(v$ics_matrix > 0) / 2),
    paste(names(v$comparison$results)[sapply(v$comparison$results, function(z) !is.null(z$error))], collapse = ",")))
writeLines(c(r$status, r$m, s), out)
