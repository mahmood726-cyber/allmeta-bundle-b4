# Builds corpus/corpus.json: data sets (C1 sample, C2 MBNMAdose, C3 probes), target doses and the run list.
# Rscript --no-environ R/build_corpus.R   (from the archive root)
source("R/common.R")
suppressPackageStartupMessages(library(jsonlite))
check_versions()

ds <- list()

# C1: the page's built-in SAMPLE_CSV, read from the page source itself
app <- readLines("app/original/app.js", warn = FALSE)
i0 <- grep("const SAMPLE_CSV = `study,treatment,dose,effect,se", app, fixed = TRUE)
i1 <- i0 + which(grepl("`;", app[(i0 + 1):(i0 + 40)], fixed = TRUE))[1]
txt <- app[i0:i1]; txt[1] <- sub("^.*`", "", txt[1]); txt[length(txt)] <- sub("`;.*$", "", txt[length(txt)])
smp <- read.csv(text = paste(txt, collapse = "\n"), stringsAsFactors = FALSE)
ds$sample <- data.frame(study = smp$study, treatment = smp$treatment, dose = smp$dose, effect = smp$effect, se = smp$se)

# C2: MBNMAdose data sets
getd <- function(nm) { e <- new.env(); data(list = nm, package = "MBNMAdose", envir = e); get(nm, e) }
logit_arm <- function(r, n) {
  cc <- ifelse(r == 0 | r == n, 0.5, 0)
  a <- r + cc; b <- n - r + cc
  list(effect = log(a / b), se = sqrt(1 / a + 1 / b))
}
relabel <- function(study, agent, dose, effect, se) {
  data.frame(study = as.character(study), treatment = ifelse(dose == 0, "Placebo", as.character(agent)),
             dose = as.numeric(dose), effect = as.numeric(effect), se = as.numeric(se), stringsAsFactors = FALSE)
}
for (nm in c("alog_pcfb", "gout", "osteopain")) {
  x <- getd(nm); ds[[nm]] <- relabel(x$studyID, x$agent, x$dose, x$y, x$se)
}
for (nm in c("psoriasis75", "ssri", "triptans")) {
  x <- getd(nm); l <- logit_arm(x$r, x$n); ds[[nm]] <- relabel(x$studyID, x$agent, x$dose, l$effect, l$se)
}

# C3: probes (hand-made numbers)
ds$probe_a <- data.frame(study = c("S1","S1","S2","S2","S3","S3","S3"),
  treatment = c("Placebo","A","Placebo","A","Placebo","A","B"), dose = c(0,5,0,10,0,20,10),
  effect = c(0,0.31,0.05,0.52,-0.02,0.71,0.40), se = c(0.10,0.12,0.11,0.13,0.09,0.12,0.15))
ds$probe_b <- rbind(ds$probe_a, data.frame(study = c("X1","X1"), treatment = c("C","C"), dose = c(5,10),
  effect = c(0.20,0.33), se = c(0.10,0.11)))
ds$probe_c <- data.frame(study = c("S1","S1","S1","S2","S2","S3","S3","S4","S4"),
  treatment = c("Placebo","A","D","Placebo","A","Placebo","D","Placebo","A"), dose = c(0,5,5,0,10,0,10,0,20),
  effect = c(0,0.28,0.15,0.02,0.49,-0.03,0.30,0.01,0.66), se = c(0.10,0.12,0.12,0.11,0.13,0.10,0.14,0.09,0.12))
ds$probe_d <- transform(ds$probe_c, se = 0.1)

target <- sapply(ds, function(d) median(d$dose[d$dose > 0]))

# dose-split variant of every C1/C2 data set: node = agent@dose, dose-0 arms = Placebo
split_of <- function(d) { d$treatment <- ifelse(d$dose == 0, "Placebo", paste0(d$treatment, "@", as.character(d$dose))); d }
c12 <- c("sample", "alog_pcfb", "gout", "osteopain", "psoriasis75", "ssri", "triptans")
for (nm in c12) ds[[paste0(nm, "__split")]] <- split_of(ds[[nm]])

runs <- list()
models <- c("log_linear", "rcs", "fp", "emax", "hill")
modes <- c("fe", "dl", "reml", "pm", "sj", "eb")
for (nm in names(ds)[!grepl("__split$", names(ds))]) for (m in models) for (fb in c(FALSE, TRUE)) for (md in modes) for (ma in c(TRUE, FALSE)) {
  runs[[length(runs) + 1]] <- list(id = sprintf("%s|%s|fb%d|%s|ma%d", nm, m, fb, md, ma), dataset = nm, kind = "agent",
    model = m, freeBaseline = fb, mode = md, multiArm = ma, targetDose = unname(target[nm]), reference = "Placebo")
}
for (nm in c12) for (ma in c(FALSE, TRUE)) {
  sp <- paste0(nm, "__split")
  runs[[length(runs) + 1]] <- list(id = sprintf("%s|log_linear|fb0|fe|ma%d", sp, ma), dataset = sp, kind = "split",
    model = "log_linear", freeBaseline = FALSE, mode = "fe", multiArm = ma, targetDose = unname(target[nm]), reference = "Placebo")
}

csv_of <- function(d) paste(c("study,treatment,dose,effect,se",
  sprintf("%s,%s,%s,%s,%s", d$study, d$treatment, format(d$dose, digits = 17, trim = TRUE),
          sprintf("%.17g", d$effect), sprintf("%.17g", d$se))), collapse = "\n")
out <- list(built_with = versions_string(),
  datasets = lapply(ds, function(d) list(rows = d, csv = csv_of(d))),
  runs = runs)
dir.create("corpus", showWarnings = FALSE)
writeLines(toJSON(out, auto_unbox = TRUE, digits = NA, pretty = FALSE), "corpus/corpus.json")
cat(sprintf("corpus: %d data sets, %d runs (%d agent, %d split)\n", length(ds), length(runs),
  sum(sapply(runs, `[[`, "kind") == "agent"), sum(sapply(runs, `[[`, "kind") == "split")))
