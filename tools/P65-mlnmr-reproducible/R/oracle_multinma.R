# T6: multinma fits. 4 chains, 2000 iterations (1000 warmup), pinned seed; one pre-registered escalation to 4000/2000.
source("R/common.R")
suppressPackageStartupMessages({library(multinma); library(jsonlite)})
check_versions()
nets <- read_nets(); SEED <- 20261104L
smry <- function(f) { p <- intersect(c("d", "beta"), f$stanfit@model_pars); summary(f, pars = p) }
good <- function(s) { p <- s[grepl("^(d|beta)\\[", s$parameter), ]; all(p$Rhat <= 1.01) && all(p$Bulk_ESS >= 400) && all(p$Tail_ESS >= 400) }
fit_case <- function(id, mk) {
  iter <- 2000L; f <- quiet(mk(iter)); s <- as.data.frame(smry(f))
  if (!good(s)) { iter <- 4000L; f <- quiet(mk(iter)); s <- as.data.frame(smry(f)) }
  div <- sum(vapply(rstan::get_sampler_params(f$stanfit, inc_warmup = FALSE), function(m) sum(m[, "divergent__"]), 0))
  p <- s[grepl("^(d|beta)\\[", s$parameter), c("parameter", "mean", "sd", "Bulk_ESS", "Tail_ESS", "Rhat")]
  p$case <- id; p$iter <- iter; p$divergences <- div; p
}
out <- list()
d <- long_of(nets$parkinsons)
net <- quiet(set_agd_arm(d, study = study, trt = trt, y = value, se = se, sample_size = n, trt_ref = "T01"))
out$m1 <- fit_case("parkinsons", function(iter) nma(net, trt_effects = "fixed", prior_intercept = normal(0, 100), prior_trt = normal(0, 100),
                   chains = 4, iter = iter, warmup = iter %/% 2, seed = SEED, refresh = 0))
ml_net <- function(n) {
  ip <- list(); ag <- list()
  for (s in n$studies) for (a in s$arms) {
    if (isTRUE(s$ipd)) ip[[length(ip) + 1]] <- data.frame(study = s$study_id, trt = a$trt, y = unlist(a$y), cv = unlist(a$x))
    else ag[[length(ag) + 1]] <- data.frame(study = s$study_id, trt = a$trt, y = a$value, se = a$se, n = a$n, x_mean = a$xmean, x_sd = a$xsd)
  }
  ip <- do.call(rbind, ip); ag <- do.call(rbind, ag)
  nt <- combine_network(set_ipd(ip, study = study, trt = trt, y = y),
                        set_agd_arm(ag, study = study, trt = trt, y = y, se = se, sample_size = n), trt_ref = "T01")
  add_integration(nt, cv = distr(qnorm, mean = x_mean, sd = x_sd), n_int = 1024)  # A3, was 32
}
for (id in c("ml1", "ml2")) {
  nt <- quiet(ml_net(nets[[id]]))
  out[[id]] <- local({ nt <- nt; fit_case(id, function(iter) nma(nt, trt_effects = "fixed", regression = ~ cv * .trt, center = FALSE,
                      likelihood = "normal", link = "identity",
                      prior_intercept = normal(0, 100), prior_trt = normal(0, 100), prior_reg = normal(0, 100), prior_aux = half_normal(10),
                      chains = 4, iter = iter, warmup = iter %/% 2, seed = SEED, refresh = 0)) })
}
o <- do.call(rbind, out); write.csv(o, "results/multinma.csv", row.names = FALSE)
print(o, row.names = FALSE)
