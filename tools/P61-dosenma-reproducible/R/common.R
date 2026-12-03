# Shared helpers. Packages are read from the folder in env var P61_RLIB, else ../Rlib (lane layout), then the system library.
rlib <- Sys.getenv("P61_RLIB", "")
if (!nzchar(rlib)) rlib <- normalizePath(file.path("..", "Rlib"), mustWork = FALSE)
if (dir.exists(rlib)) .libPaths(c(rlib, .libPaths()))

REQUIRED <- c(R = "4.6.0", jsonlite = "2.0.0", metafor = "5.2-1", netmeta = "3.7-0", MBNMAdose = "0.5.1", Hmisc = "5.3-0")

check_versions <- function() {
  have <- c(R = paste(R.version$major, R.version$minor, sep = "."))
  for (p in setdiff(names(REQUIRED), "R")) {
    v <- tryCatch(as.character(packageVersion(p)), error = function(e) NA_character_)
    have[p] <- if (is.na(v)) "MISSING" else gsub("\\.(\\d+)$", "-\\1", v)
  }
  # packageVersion prints 5.2.1 for "5.2-1"; compare on the dotted form
  norm <- function(x) gsub("-", ".", x)
  bad <- names(REQUIRED)[norm(have[names(REQUIRED)]) != norm(REQUIRED)]
  if (length(bad)) {
    cat("VERSION CHECK FAILED:\n"); print(rbind(required = REQUIRED, found = have[names(REQUIRED)]))
    quit(status = 2)
  }
  invisible(TRUE)
}

versions_string <- function() paste(sprintf("%s %s", names(REQUIRED), REQUIRED), collapse = "; ")

TOL_EXACT <- 1e-9      # closed forms (Q1, Q2, Q3 DL/SJ)
TOL_ITER <- 1e-7       # iterative tau^2 (Q3 REML/PM/EB)
within_tol <- function(app, ref, tol) {
  ok <- is.finite(app) & is.finite(ref) & abs(app - ref) <= tol * pmax(1, abs(ref))
  ok[is.na(ok)] <- FALSE
  ok
}
