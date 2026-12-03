# Shared helpers. Packages from the folder in P57_RLIB if set, else the default library; versions asserted fail-closed.
if (nzchar(Sys.getenv("P57_RLIB"))) .libPaths(c(Sys.getenv("P57_RLIB"), .libPaths()))
REQ <- c(netmeta = "3.7.0", meta = "8.5.0", jsonlite = "2.0.0")
check_versions <- function() {
  ok <- TRUE
  if (paste(R.version$major, R.version$minor, sep = ".") != "4.6.0") { cat("VERSION FAIL: R", R.version.string, "\n"); ok <- FALSE }
  for (p in names(REQ)) {
    v <- tryCatch(as.character(packageVersion(p)), error = function(e) NA)
    if (is.na(v) || v != REQ[[p]]) { cat("VERSION FAIL:", p, v, "needed", REQ[[p]], "\n"); ok <- FALSE }
  }
  if (!ok) quit(status = 2)
  invisible(TRUE)
}
TOL <- 1e-9
close_enough <- function(app, ref) is.finite(app) & is.finite(ref) & abs(app - ref) <= TOL * pmax(1, abs(ref))
