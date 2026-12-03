# Pinned oracle versions; every R entry point sources this file and stops on any mismatch (fail-closed).
PINNED <- c(R = "4.6.0", poth = "0.3.0", netmeta = "3.7.0", meta = "8.5.0", jsonlite = "2.0.0")
# Optional extra library: command-line argument --lib=<path> (or environment variable POTH_RLIB).
lane_lib <- sub("^--lib=", "", grep("^--lib=", commandArgs(TRUE), value = TRUE))
if (!length(lane_lib)) lane_lib <- Sys.getenv("POTH_RLIB", "")
if (nzchar(lane_lib[1]) && dir.exists(lane_lib[1])) .libPaths(c(lane_lib[1], .libPaths()))
check_versions <- function() {
  got <- c(R = as.character(getRversion()))
  for (p in names(PINNED)[-1]) {
    if (!requireNamespace(p, quietly = TRUE)) stop("VERSION CHECK FAILED: package '", p, "' not installed (need ", PINNED[[p]], ")", call. = FALSE)
    got[p] <- as.character(packageVersion(p))
  }
  bad <- names(PINNED)[got[names(PINNED)] != PINNED]
  if (length(bad)) stop("VERSION CHECK FAILED: ", paste0(bad, " = ", got[bad], " (need ", PINNED[bad], ")", collapse = "; "), call. = FALSE)
  cat("versions OK:", paste0(names(got), " ", got, collapse = ", "), "\n")
  invisible(got)
}
