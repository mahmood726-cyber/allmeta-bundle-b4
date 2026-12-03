# Shared setup: library path, fail-closed version checks, tolerance rule.
local({
  lib <- Sys.getenv("P58_RLIB", "")
  if (!nzchar(lib)) lib <- normalizePath(file.path("..", "Rlib"), winslash = "/", mustWork = FALSE)
  if (dir.exists(lib)) .libPaths(c(lib, .libPaths()))
})
suppressPackageStartupMessages({ library(jsonlite); library(metafor); library(netmeta); library(ebal) })

EXPECTED_VERSIONS <- c(metafor = "5.2.1", metadat = "1.6.0", netmeta = "3.7.0", ebal = "0.2.1",
                       jsonlite = "2.0.0", ggplot2 = "4.0.3")
check_versions <- function() {
  bad <- character(0)
  if (paste(R.version$major, R.version$minor, sep = ".") != "4.6.0") bad <- c(bad, paste("R", R.version.string))
  for (p in names(EXPECTED_VERSIONS)) {
    v <- tryCatch(as.character(packageVersion(p)), error = function(e) "absent")
    if (v != EXPECTED_VERSIONS[[p]]) bad <- c(bad, sprintf("%s %s (expected %s)", p, v, EXPECTED_VERSIONS[[p]]))
  }
  if (length(bad)) { cat("VERSION CHECK FAILED:\n", paste(" ", bad, collapse = "\n"), "\n"); quit(status = 2) }
  cat("versions OK: R 4.6.0,", paste(names(EXPECTED_VERSIONS), EXPECTED_VERSIONS, collapse = ", "), "\n")
}

TOL <- 1e-9
close_enough <- function(a, r, tol = TOL) {
  if (is.null(a) || is.null(r)) return(FALSE)
  a <- suppressWarnings(as.numeric(a)); r <- suppressWarnings(as.numeric(r))
  if (length(a) != 1 || length(r) != 1) return(FALSE)
  if (is.na(r) && is.na(a)) return(TRUE)
  if (is.na(r) || is.na(a)) return(FALSE)
  if (is.infinite(r) || is.infinite(a)) return(identical(a, r))
  abs(a - r) <= tol * max(1, abs(r))
}
write_json17 <- function(x, path) writeLines(toJSON(x, auto_unbox = TRUE, digits = I(17), null = "null", na = "null", pretty = FALSE), path)
read_json1 <- function(path) fromJSON(path, simplifyVector = FALSE)
