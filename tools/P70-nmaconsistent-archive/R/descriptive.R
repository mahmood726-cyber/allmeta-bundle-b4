# P70 descriptive runs (PREREG 6, A3): networks R + seed-1 C; each call in its own process, killed after 120 s.
# Usage: Rscript --vanilla R/descriptive.R [outfile=results/descriptive.csv]
source("R/common.R")
args <- commandArgs(trailingOnly = TRUE); outf <- if (length(args)) args[1] else "results/descriptive.csv"
man <- read_manifest(); incl <- jsonlite::fromJSON("expected/inclusion_3.6-1.json", simplifyVector = FALSE)
rs <- file.path(R.home("bin"), "Rscript"); tmp <- file.path(P70_ROOT, "_tmp", "desc1"); dir.create(tmp, recursive = TRUE, showWarnings = FALSE)
rows <- list(); tim <- list()
for (e in man) {
  if (!isTRUE(incl[[e$id]]$included) || !(e$kind == "R" || isTRUE(e$seed == 1))) next
  ms <- c("kl_inconsistency", "sid_inconsistency", "gnn_inconsistency", "contrast_inconsistency", if (e$kind == "R") "ensemble_nma")
  for (m in ms) {
    of <- file.path(tmp, paste0(e$id, "__", m, ".txt")); unlink(of)
    unlink(paste0(of, ".ready")); system2(rs, c("--vanilla", "R/desc_one.R", e$id, m, of), stdout = FALSE, stderr = FALSE, wait = FALSE)
    t0 <- NA; code <- 0L; ts <- proc.time()[["elapsed"]]
    repeat { Sys.sleep(1)
      if (file.exists(of)) break
      if (is.na(t0) && proc.time()[["elapsed"]] - ts > 900) { code <- 125L; break }
      if (is.na(t0) && file.exists(paste0(of, ".ready"))) { rd <- readLines(paste0(of, ".ready")); pid <- as.integer(rd[1]); t0 <- proc.time()[["elapsed"]] }
      if (!is.na(t0) && proc.time()[["elapsed"]] - t0 > 120) { tools::pskill(pid); code <- 124L; Sys.sleep(2); break } }
    dt <- if (is.na(t0)) NA else proc.time()[["elapsed"]] - t0
    if (file.exists(of)) { z <- readLines(of); st <- z[1]; msg <- z[2]; sm <- z[3] } else { st <- if (identical(code, 124L)) "timeout" else if (identical(code, 125L)) "setup over 900 s" else "no output"; msg <- ""; sm <- "" }
    rows[[length(rows) + 1]] <- data.frame(network = e$id, kind = e$kind, method = m, status = st, message = msg, summary = sm, stringsAsFactors = FALSE)
    tim[[length(tim) + 1]] <- data.frame(network = e$id, method = m, seconds = round(dt, 1), exit = code)
    cat(e$id, m, st, "\n")
  }
}
write.csv(do.call(rbind, rows), outf, row.names = FALSE)
write.csv(do.call(rbind, tim), sub(".csv", "_timing.csv", outf, fixed = TRUE), row.names = FALSE)
