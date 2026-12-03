# P70 common helpers: paths, netmeta loading, network building, tolerance, tool loading.
# Run from the archive root. Base R + netmeta (+ jsonlite, digest).

P70_ROOT <- normalizePath(".", winslash = "/")
TOL_ABS <- 1e-9
TOL_REL <- 1e-9
SEED0 <- 20261202L
NETMETA_37_LIB <- "C:/Users/mahmo/wt/rlib2"

load_netmeta <- function(version = c("3.6-1", "3.7-0")) {
  version <- match.arg(version)
  if (version == "3.7-0") {
    if (!dir.exists(NETMETA_37_LIB)) stop("netmeta 3.7-0 library not found: ", NETMETA_37_LIB)
    .libPaths(c(NETMETA_37_LIB, .libPaths()))
  }
  suppressPackageStartupMessages(library(netmeta))
  v <- as.character(packageVersion("netmeta"))
  want <- if (version == "3.6-1") "3.6.1" else "3.7.0"
  if (v != want) stop("expected netmeta ", want, ", loaded ", v)
  v
}

within_tol <- function(x, ref) {
  ok <- is.numeric(x) && length(x) == 1 && is.finite(x) && is.finite(ref)
  ok && abs(x - ref) <= TOL_ABS + TOL_REL * abs(ref)
}

fmt17 <- function(x) ifelse(is.na(x), "NA", sprintf("%.17g", x))

read_fixture <- function(path) read.csv(path, stringsAsFactors = FALSE, colClasses = c(
  studlab = "character", kind = "character", treat1 = "character", treat2 = "character",
  TE = "numeric", seTE = "numeric", treat = "character", mean = "numeric", sd = "numeric", n = "numeric"))

# Build a netmeta object for one manifest entry (constructed: fixture csv; real: netmeta data set recipe).
build_network <- function(entry) {
  if (entry$kind == "C") {
    fx <- read_fixture(file.path(P70_ROOT, "fixtures", paste0(entry$id, ".csv")))
    two <- fx[fx$kind == "contrast", c("studlab", "treat1", "treat2", "TE", "seTE")]
    arm <- fx[fx$kind == "arm", ]
    dat <- two
    if (nrow(arm) > 0) {
      pw <- meta::pairwise(treat = arm$treat, mean = arm$mean, sd = arm$sd, n = arm$n,
                           studlab = arm$studlab, sm = "MD")
      dat <- rbind(dat, data.frame(studlab = pw$studlab, treat1 = pw$treat1, treat2 = pw$treat2,
                                   TE = pw$TE, seTE = pw$seTE, stringsAsFactors = FALSE))
    }
    return(netmeta::netmeta(TE, seTE, treat1, treat2, studlab, data = dat, sm = "MD"))
  }
  e <- new.env()
  utils::data(list = entry$id, package = "netmeta", envir = e)
  d <- get(entry$id, envir = e)
  pw <- meta::pairwise; nm <- netmeta::netmeta
  switch(entry$id,
    Senn2013 = nm(TE, seTE, treat1, treat2, studlab, data = d, sm = "MD"),
    Linde2016 = nm(lnOR, selnOR, treat1, treat2, id, data = d, sm = "OR"),
    smokingcessation = nm(pw(list(treat1, treat2, treat3), event = list(event1, event2, event3),
                             n = list(n1, n2, n3), data = d, sm = "OR")),
    parkinson = nm(pw(list(Treatment1, Treatment2, Treatment3), n = list(n1, n2, n3),
                      mean = list(y1, y2, y3), sd = list(sd1, sd2, sd3), studlab = Study, data = d, sm = "MD")),
    Franchini2012 = nm(pw(list(Treatment1, Treatment2, Treatment3), n = list(n1, n2, n3),
                          mean = list(y1, y2, y3), sd = list(sd1, sd2, sd3), studlab = Study, data = d, sm = "MD")),
    Stowe2010 = nm(pw(list(t1, t2, t3), n = list(n1, n2, n3),
                      mean = list(y1, y2, y3), sd = list(sd1, sd2, sd3), studlab = study, data = d, sm = "MD")),
    Woods2010 = nm(pw(treatment, event = r, n = N, studlab = author, data = d, sm = "OR")),
    Baker2009 = nm(pw(treatment, event = exac, n = total, studlab = id, data = d, sm = "OR")),
    Dogliotti2014 = nm(pw(treatment, event = stroke, n = total, studlab = id, data = d, sm = "OR")),
    Dong2013 = nm(pw(treatment, event = death, n = randomized, studlab = id, data = d, sm = "OR")),
    Gurusamy2011 = nm(pw(treatment, event = death, n = n, studlab = study, data = d, sm = "OR")),
    Linde2015 = nm(pw(list(treatment1, treatment2, treatment3), event = list(resp1, resp2, resp3),
                      n = list(n1, n2, n3), studlab = id, data = d, sm = "OR")),
    dietaryfat = nm(pw(list(treat1, treat2, treat3), event = list(d1, d2, d3),
                       time = list(years1, years2, years3), studlab = ID, data = d, sm = "IRR")),
    stop("unknown data set ", entry$id))
}

read_manifest <- function() jsonlite::fromJSON(file.path(P70_ROOT, "fixtures", "manifest.json"), simplifyDataFrame = FALSE)

# Load the tool (no install): sys.source of R/ files in DESCRIPTION Collate order into one environment.
load_tool <- function(dir = file.path(P70_ROOT, "tool")) {
  desc <- read.dcf(file.path(dir, "DESCRIPTION"))
  coll <- strsplit(gsub("[\r\n]", " ", desc[1, "Collate"]), "'")[[1]]
  coll <- trimws(coll); coll <- coll[nzchar(coll)]
  env <- new.env(parent = globalenv())
  for (f in coll) sys.source(file.path(dir, "R", f), envir = env, keep.source = FALSE)
  env
}

quiet <- function(expr) { out <- NULL; res <- NULL
  out <- utils::capture.output(res <- withCallingHandlers(expr,
    warning = function(w) invokeRestart("muffleWarning"), message = function(m) invokeRestart("muffleMessage")))
  res }

git_blob_sha <- function(path) {
  raw <- readBin(path, "raw", file.info(path)$size)
  hdr <- charToRaw(paste0("blob ", length(raw)))
  digest::digest(c(hdr, as.raw(0), raw), algo = "sha1", serialize = FALSE)
}
