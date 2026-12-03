#' Spectral Inconsistency Detection (SID) for Network Meta-Analysis
#'
#' This function implements a novel spectral method for detecting inconsistency 
#' in NMA networks by analyzing the eigenvalues and eigenvectors of the 
#' graph Laplacian.
#'
#' @details
#' SID treats the NMA network as a weighted graph where edge weights correspond 
#' to the precision (1/variance) of the direct evidence. Inconsistency is 
#' detected as "high-frequency noise" in the graph signal of treatment effects.
#'
#' Specifically, SID:
#' \enumerate{
#'   \item Constructs the Weighted Graph Laplacian (L) of the network.
#'   \item Performs an Eigen-decomposition of L.
#'   \item Projects the treatment effects onto the Laplacian spectrum.
#'   \item Identifies comparisons that contribute disproportionately to the 
#'         high-frequency spectral energy (the "Inconsistency Spectrum").
#' }
#'
#' @param network A netmeta object.
#' @param alpha Significance level for spectral flagging (default: 0.05).
#' @return An object of class \code{"sid_nma"} containing spectral diagnostics.
#' @export
sid_inconsistency <- function(network, alpha = 0.05) {
  
  if (!requireNamespace("netmeta", quietly = TRUE)) {
    stop("Package 'netmeta' is required.")
  }
  
  cat("=== Spectral Inconsistency Detection (SID) ===
")
  cat("Analyzing graph spectrum of the NMA network...

")
  
  # 1. Build the Adjacency and Degree Matrices (Weighted by Precision)
  treats <- unique(c(network$treat1, network$treat2))
  n_nodes <- length(treats)
  A <- matrix(0, nrow = n_nodes, ncol = n_nodes)
  rownames(A) <- colnames(A) <- treats
  
  # Precision weighting
  for (i in 1:nrow(network$studies)) {
    u <- network$treat1[i]
    v <- network$treat2[i]
    w <- 1 / (network$seTE[i]^2)
    A[u, v] <- A[u, v] + w
    A[v, u] <- A[v, u] + w
  }
  
  # Degree Matrix
  D <- diag(rowSums(A))
  
  # 2. Construct the Graph Laplacian
  # L = D - A
  L <- D - A
  
  # 3. Eigen-decomposition
  e <- eigen(L)
  # Eigenvalues represent "frequencies" of the graph
  lambdas <- e$values
  # Eigenvectors represent "graph harmonics"
  U <- e$vectors
  
  # 4. Spectral Analysis of Treatment Effects
  # Get treatment effects (relative to reference)
  # We use the NMA estimates as the "signal" on the graph
  signal <- network$TE.random[treats[1], ] # Signal relative to first treatment
  signal[is.na(signal)] <- 0
  
  # Project signal onto Laplacian basis (Graph Fourier Transform)
  gft <- t(U) %*% signal
  
  # 5. Inconsistency Detection
  # Inconsistency lives in the "high-frequency" eigenvectors (large lambdas)
  # We calculate the Spectral Energy Distribution
  energy <- gft^2
  
  # Flag "Spectral Peaks" in the high-frequency range
  # Higher eigenvalues (> mean) associated with high energy indicate inconsistency
  spectral_threshold <- mean(energy) + qnorm(1 - alpha) * sd(energy)
  inconsistent_modes <- which(energy > spectral_threshold & lambdas > mean(lambdas))
  
  # 6. Map back to edges
  # Which comparisons contribute to these inconsistent modes?
  edge_scores <- numeric(nrow(network$studies))
  for (m in inconsistent_modes) {
    vec <- U[, m]
    for (i in 1:nrow(network$studies)) {
      u_idx <- which(treats == network$treat1[i])
      v_idx <- which(treats == network$treat2[i])
      # Edge contribution to mode m is related to the difference in the eigenvector
      edge_scores[i] <- edge_scores[i] + abs(vec[u_idx] - vec[v_idx]) * energy[m]
    }
  }
  
  # Create results
  results <- list(
    eigenvalues = lambdas,
    eigenvectors = U,
    gft = gft,
    energy = energy,
    edge_scores = edge_scores,
    flagged_edges = which(edge_scores > quantile(edge_scores, 1 - alpha)),
    n_modes = length(inconsistent_modes)
  )
  
  class(results) <- "sid_nma"
  return(results)
}

#' Plot SID Spectrum
#' @export
plot.sid_nma <- function(x, ...) {
  plot(x$eigenvalues, x$energy, 
       main = "NMA Spectral Energy Distribution",
       xlab = "Eigenvalue (Graph Frequency)",
       ylab = "Spectral Energy (Inconsistency Signal)",
       pch = 19, col = ifelse(x$energy > mean(x$energy), "red", "black"))
  abline(h = mean(x$energy), lty = 2)
}
