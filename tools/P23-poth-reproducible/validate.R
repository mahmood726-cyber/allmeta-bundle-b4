# One-command validation: Rscript validate.R [--lib=<R library>]   (run from the archive root)
# 1. refuses unless R and the oracle packages are exactly R 4.6.0, poth 0.3-0, netmeta 3.7-0, meta 8.5-0, jsonlite 2.0.0,
#    and Node.js is available;
# 2. SHA-256 checks the complete inventory (SOURCE_SHA256.json);
# 3. regenerates the R reference from scratch (analysis/make_reference.R: netmeta fits, netrank, rankogram, poth) and requires it
#    to equal the archived reference/reference.json (numbers within 1e-12 relative, everything else identical);
# 4. runs the POTH page's own scripts in Node (analysis/harness.js) against the FRESH reference for the original page
#    (allmeta 1cb3f84, expected to fail five input-handling probes) and the fixed page, and the three planted
#    defects on the fixed page (each must FAIL); every count must equal expected/paper_values.json.
# Any failure exits nonzero. No package is installed; no network access is needed.
start <- proc.time()[["elapsed"]]
source("analysis/versions.R")
cat(".libPaths():\n"); print(.libPaths()); cat(R.version.string, "\n")
check_versions()
node <- Sys.getenv("NODE", unset = "node")
nv <- tryCatch(system2(node, "--version", stdout = TRUE), error = function(e) NA_character_)
if (is.na(nv[1]) || !grepl("^v[0-9]+", nv[1])) stop("Node.js not found (set NODE to the node executable)", call. = FALSE)
cat("node", nv[1], "\nVersion check PASS\n")

pins <- jsonlite::fromJSON("SOURCE_SHA256.json", simplifyVector = FALSE)
files <- list.files(".", recursive = TRUE, all.files = TRUE, no.. = TRUE)
files <- files[!grepl("^(\\.git|\\.validate-work)/", files) & files != "SOURCE_SHA256.json"]
if (!setequal(files, names(pins))) stop("Inventory mismatch: missing ", paste(head(setdiff(names(pins), files), 5), collapse = ", "),
                                        "; extra ", paste(head(setdiff(files, names(pins)), 5), collapse = ", "), call. = FALSE)
bad <- names(pins)[unname(tools::sha256sum(names(pins))) != unlist(pins, use.names = FALSE)]
if (length(bad)) stop("SHA-256 mismatch: ", paste(head(bad, 5), collapse = ", "), call. = FALSE)
cat(sprintf("Inventory SHA-256 PASS: %d files\n", length(pins)))

work <- ".validate-work"
if (file.exists(work)) stop("Existing .validate-work refused (stale-result guard); move it aside first", call. = FALSE)
dir.create(work)
fresh <- file.path(work, "reference.json")
lib <- grep("^--lib=", commandArgs(TRUE), value = TRUE)
st <- system2(file.path(R.home("bin"), "Rscript"), c("analysis/make_reference.R", fresh, lib))
if (!identical(as.integer(st), 0L)) stop("make_reference.R failed", call. = FALSE)

# fresh vs archived reference: same structure, numbers within 1e-12 relative to max(1, |archived|)
A <- jsonlite::fromJSON("reference/reference.json", simplifyVector = FALSE); B <- jsonlite::fromJSON(fresh, simplifyVector = FALSE)
nnum <- 0L; worst <- 0
cmp <- function(a, b, where) {
  if (is.list(a) || is.list(b)) {
    if (!is.list(a) || !is.list(b) || length(a) != length(b) || !identical(names(a), names(b))) stop("reference structure differs at ", where, call. = FALSE)
    for (i in seq_along(a)) cmp(a[[i]], b[[i]], paste0(where, "/", if (is.null(names(a))) i else names(a)[i]))
  } else if (is.numeric(a) && is.numeric(b)) {
    d <- abs(a - b) / max(1, abs(a)); nnum <<- nnum + 1L; worst <<- max(worst, d)
    if (!(d <= 1e-12)) stop("fresh reference differs at ", where, ": ", a, " vs ", b, call. = FALSE)
  } else if (!identical(a, b)) stop("reference value differs at ", where, call. = FALSE)
}
cmp(A[setdiff(names(A), "versions")], B[setdiff(names(B), "versions")], "")
cat(sprintf("Fresh R reference equals archived reference: %d numbers, max relative difference %.2e\n", nnum, worst))

exp <- jsonlite::fromJSON("expected/paper_values.json", simplifyVector = FALSE)
run <- function(app, out, plant = NULL) {
  a <- c("analysis/harness.js", "--app", app, "--ref", fresh, "--out", file.path(work, out), if (!is.null(plant)) c("--plant", plant))
  line <- system2(node, a, stdout = TRUE); status <- attr(line, "status"); if (is.null(status)) status <- 0L
  cat(paste0("  ", line), sep = "\n")
  s <- jsonlite::fromJSON(file.path(work, out), simplifyVector = FALSE)$summary
  list(status = status, s = s)
}
fail <- character()
o <- run("app/original", "results-original.json")
if (o$s$passed != exp$original$passed || o$s$checks != exp$original$checks || o$status == 0L) fail <- c(fail, "original counts")
f <- run("app/fixed", "results-fixed.json")
if (f$s$passed != exp$fixed$passed || f$s$checks != exp$fixed$checks || f$status != 0L) fail <- c(fail, "fixed counts")
for (p in c("P1", "P2", "P3")) {
  r <- run("app/fixed", paste0("results-plant-", p, ".json"), p)
  if (r$status == 0L || r$s$gate != "FAIL") fail <- c(fail, paste("planted", p, "not detected"))
}
if (length(fail)) stop("VALIDATION FAILED: ", paste(fail, collapse = "; "), call. = FALSE)
cat(sprintf("Runtime: %.1f seconds\n", proc.time()[["elapsed"]] - start))
cat(sprintf("Original page (allmeta 1cb3f84, v1.8.0): %d/%d checks pass - matches expected/paper_values.json\n", o$s$passed, o$s$checks))
cat("Planted defects P1 (POTH +1e-8 relative), P2 (one configuration dropped), P3 (NMA-engine P-score +1e-8 relative): all FAIL as required\n")
cat(sprintf("%d/%d checks pass (fixed page, %s)\n", f$s$passed, f$s$checks, exp$fixed$commit_short))
