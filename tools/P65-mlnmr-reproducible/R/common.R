# Shared helpers. Package library comes from env P65_RLIB (fail closed if absent).
rlib <- Sys.getenv("P65_RLIB")
if (!nzchar(rlib) || !dir.exists(rlib)) stop("Set P65_RLIB to the lane-local R library")
.libPaths(c(rlib, .Library))
EXPECTED_VERSIONS <- c(R = "4.6.0", netmeta = "3.7.0", meta = "8.5.0", multinma = "0.9.1", rstan = "2.32.7",
                       metafor = "5.2.1", jsonlite = "2.0.0")
check_versions <- function(need_stan = TRUE) {
  chk <- names(EXPECTED_VERSIONS)
  if (!need_stan) chk <- setdiff(chk, c("multinma", "rstan"))
  got <- c(R = as.character(getRversion()))
  for (p in setdiff(chk, "R")) got[p] <- as.character(packageVersion(p))
  bad <- chk[got[chk] != EXPECTED_VERSIONS[chk]]
  if (length(bad)) stop("Version mismatch: ", paste(bad, got[bad], "expected", EXPECTED_VERSIONS[bad], collapse = "; "))
  invisible(got)
}
quiet <- function(expr) suppressWarnings(suppressMessages(expr))
long_of <- function(net) {
  do.call(rbind, lapply(net$studies, function(s) do.call(rbind, lapply(s$arms, function(a)
    data.frame(study = s$study_id, design = s$design, arm_id = a$arm_id, trt = a$trt, n = a$n,
               value = a$value, se = if (is.null(a$se)) NA_real_ else a$se, stringsAsFactors = FALSE)))))
}
read_nets <- function(path = "corpus/networks.json") jsonlite::fromJSON(path, simplifyVector = FALSE)
