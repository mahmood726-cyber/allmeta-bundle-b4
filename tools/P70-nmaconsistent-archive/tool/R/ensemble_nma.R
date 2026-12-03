#' Ensemble Network Meta-Analysis (E-NMA)
#'
#' This function implements a consensus-based ensemble approach to network 
#' meta-analysis. It runs multiple inconsistency detection methods and 
#' synthesizes their results to produce "inconsistency-robust" treatment effects.
#'
#' @param network A netmeta object from the \code{netmeta} package.
#' @param methods Vector of inconsistency detection methods to include 
#'   (default: all standard methods in \code{nmaconsistent}).
#' @param weighting_strategy Strategy for resolving disagreements ("consensus", 
#'   "conservative", or "probabilistic").
#' @param n_bootstrap Number of bootstrap iterations for the ensemble (default: 500).
#' @return An object of class \code{"ensemble_nma"} containing arbitrated effects.
#' @export
ensemble_nma <- function(network, 
                         methods = c("kl_divergence", "local_global_hybrid", "bootstrap"),
                         weighting_strategy = "consensus",
                         n_bootstrap = 500) {
  
  if (!requireNamespace("netmeta", quietly = TRUE)) {
    stop("Package 'netmeta' is required.")
  }
  
  cat("=== Starting Ensemble Network Meta-Analysis (E-NMA) ===

")
  
  # 1. Run the Multi-Method Comparison
  # This identifies which comparisons/loops are flagged by which methods
  comparison <- compare_all_methods(network, methods = methods, 
                                    bootstrap_replications = n_bootstrap)
  
  # 2. Map the Inconsistency Landscape
  # Calculate an Inconsistency Confidence Score (ICS) for each edge in the network
  # ICS = Proportion of methods that flagged the comparison as inconsistent
  ics_matrix <- calculate_ics_matrix(network, comparison)
  
  # 3. Perform Locally-Weighted Synthesis
  # We re-run the NMA, but for edges with high ICS, we "relax" the consistency 
  # constraint or inflate the localized heterogeneity.
  
  cat("Synthesizing arbitrated treatment effects...
")
  
  # For the ensemble, we calculate a "Robustness-Adjusted" standard error
  # se_adj = se_orig * (1 + ICS)
  # This down-weights evidence from comparisons where methods disagree.
  
  adj_data <- data.frame(
    TE = network$TE,
    seTE = network$seTE,
    treat1 = network$treat1,
    treat2 = network$treat2,
    studlab = network$studlab
  )
  
  # Apply the ICS adjustment
  for (i in 1:nrow(adj_data)) {
    t1 <- adj_data$treat1[i]
    t2 <- adj_data$treat2[i]
    score <- ics_matrix[t1, t2]
    
    # Heuristic adjustment: inflate variance proportional to inconsistency confidence
    # If ICS = 1 (all methods agree it's inconsistent), SE is doubled.
    adj_data$seTE[i] <- adj_data$seTE[i] * (1 + score)
  }
  
  # Fit the final Robust Ensemble NMA
  ensemble_fit <- netmeta::netmeta(
    TE = adj_data$TE,
    seTE = adj_data$seTE,
    treat1 = adj_data$treat1,
    treat2 = adj_data$treat2,
    studlab = adj_data$studlab,
    sm = network$sm,
    comb.fixed = network$comb.fixed,
    comb.random = network$comb.random
  )
  
  # 4. Create Result Object
  result <- list(
    ensemble_fit = ensemble_fit,
    original_fit = network,
    comparison = comparison,
    ics_matrix = ics_matrix,
    weighting_strategy = weighting_strategy,
    summary = summary(ensemble_fit)
  )
  
  class(result) <- "ensemble_nma"
  return(result)
}

#' Calculate Inconsistency Confidence Score (ICS) Matrix
#' @keywords internal
calculate_ics_matrix <- function(network, comparison) {
  treats <- unique(c(network$treat1, network$treat2))
  n <- length(treats)
  ics <- matrix(0, nrow = n, ncol = n)
  rownames(ics) <- colnames(ics) <- treats
  
  methods <- names(comparison$results)
  n_methods <- length(methods)
  
  for (m in methods) {
    res <- comparison$results[[m]]
    if (!is.null(res$error)) next
    
    # If method flags loops
    if (!is.null(res$flagged_loops)) {
      for (loop in res$flagged_loops) {
        # Split loop into edges (e.g., "A-B-C" -> "A-B", "B-C", "C-A")
        nodes <- strsplit(loop, "-")[[1]]
        for (i in 1:length(nodes)) {
          u <- nodes[i]
          v <- if (i < length(nodes)) nodes[i+1] else nodes[1]
          ics[u, v] <- ics[u, v] + (1/n_methods)
          ics[v, u] <- ics[v, u] + (1/n_methods)
        }
      }
    }
    
    # If method flags comparisons directly
    if (!is.null(res$significant_comparisons)) {
      for (comp in res$significant_comparisons) {
        nodes <- strsplit(comp, "-")[[1]]
        u <- nodes[1]
        v <- nodes[2]
        ics[u, v] <- ics[u, v] + (1/n_methods)
        ics[v, u] <- ics[v, u] + (1/n_methods)
      }
    }
  }
  
  return(ics)
}

#' Print Method for E-NMA
#' @export
print.ensemble_nma <- function(x, ...) {
  cat("Ensemble Network Meta-Analysis (E-NMA) Results
")
  cat("==============================================

")
  cat("Consensus Strategy:", x$weighting_strategy, "
")
  cat("Arbitrated comparisons flagged for inconsistency:", sum(x$ics_matrix > 0) / 2, "

")
  
  cat("Top Treatment Rankings (Arbitrated vs Original):
")
  # Compare P-scores or rankings
  orig_rank <- rank(-x$original_fit$Pscore.random)
  ens_rank <- rank(-x$ensemble_fit$Pscore.random)
  
  rank_comp <- data.frame(
    Treatment = names(orig_rank),
    Original_Rank = orig_rank,
    Ensemble_Rank = ens_rank,
    Change = ens_rank - orig_rank
  )
  print(rank_comp[order(rank_comp$Ensemble_Rank), ])
  
  cat("
Use summary() for detailed effect estimates.
")
}
