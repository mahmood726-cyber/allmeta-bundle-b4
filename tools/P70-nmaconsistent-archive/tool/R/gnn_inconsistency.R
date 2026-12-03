#' Graph Neural Network / Heuristic Inconsistency Detection for Network Meta-Analysis
#'
#' Feature-based approach using graph heuristics to detect
#' inconsistency in network meta-analysis. Uses network structural features
#' and effect size statistics to identify potentially inconsistent comparisons.
#'
#' @details
#' NOTE: This is a HEURISTIC-BASED method that uses graph features and
#' statistical rules, not a trained Graph Neural Network. A true GNN would
#' require extensive training on simulation data and deep learning infrastructure.
#'
#' The heuristic method treats the NMA network as a graph where:
#' \itemize{
#'   \item Nodes represent treatments
#'   \item Edges represent comparisons between treatments
#'   \item Node features include treatment effects, sample sizes, etc.
#'   \item Edge features include study characteristics, effect estimates
#' }
#'
#' The heuristic approach calculates inconsistency probability based on:
#' \enumerate{
#'   \item Effect size heterogeneity (large z-scores)
#'   \item Network position (central comparisons in more loops)
#'   \item Loop membership (comparisons in closed loops)
#'   \item Sample size (smaller samples = more uncertainty)
#' }
#'
#' IMPORTANT: This method has NOT been validated through simulation.
#' The probabilities are heuristic scores, not calibrated predictive probabilities.
#' Use only as exploratory analysis alongside other validated methods.
#'
#' @param network An NMA network object from \code{\link[netmeta]{netmeta}}
#' @param model_type Type of approach: "heuristic" (default), "ensemble".
#'   The "gnn" option is retained for compatibility but uses heuristics.
#' @param threshold Probability threshold for flagging inconsistency (default: 0.5).
#' @param include_weights Return feature weights for interpretability (default: TRUE).
#'
#' @return An object of class \code{"gnn_inconsistency"} containing:
#'   \itemize{
#'     \item \code{probabilities}: Named vector of heuristic inconsistency scores
#'     \item \code{flagged_comparisons}: Comparisons with detected inconsistency
#'     \item \code{feature_weights}: Feature contribution weights for each comparison
#'     \item \code{network_features}: Extracted graph features used for scoring
#'     \item \code{model_info}: Information about the method used
#'     \item \code{call}: The matched call
#'   }
#'
#' @section Method Limitations:
#'
#' This is NOT a machine learning method. The "probabilities" are heuristic
#' scores based on graph-theoretic and statistical considerations. They have
#' NOT been calibrated or validated through simulation studies.
#'
#' For validated inconsistency detection, use:
#' \itemize{
#'   \item \code{\link{kl_inconsistency}} - KL divergence method (validated)
#'   \item \code{\link{local_global_hybrid}} - Hybrid DBT + node-splitting (validated)
#'   \item \code{\link{bootstrap_inconsistency}} - Bootstrap method (validated)
#' }
#'
#' @examples
#' \dontrun{
#' library(nmaconsistent)
#' library(netmeta)
#'
#' data(smoking_ceased, package = "netmeta")
#' fit <- netmeta::netmeta(TE, seTE, treat1, treat2, studlab,
#'                         data = smoking_ceased, sm = "OR")
#'
#' # Detect inconsistency using heuristic approach
#' result <- gnn_inconsistency(fit)
#'
#' # For validated results, use KL divergence instead:
#' result_validated <- kl_inconsistency(fit)
#' }
#'
#' @export
#' @family inconsistency detection methods
gnn_inconsistency <- function(network,
                               model_type = "heuristic",
                               threshold = 0.5,
                               include_weights = TRUE) {

  call <- match.call()

  # Validate inputs using centralized validation functions
  validate_netmeta(network)
  validate_threshold(threshold)

  # Issue warning about heuristic nature
  warning("The 'gnn_inconsistency' function uses heuristic scoring, ",
          "NOT a trained Graph Neural Network. For validated inconsistency ",
          "detection, use kl_inconsistency(), local_global_hybrid(), or ",
          "bootstrap_inconsistency().", immediate. = FALSE)

  # Extract network features
  network_features <- extract_network_features(network)

  # Run heuristic scoring (renamed from GNN inference)
  predictions <- run_heuristic_scoring(
    network_features = network_features,
    include_weights = include_weights
  )

  # Extract probabilities and flagged comparisons
  comparisons <- names(predictions$probabilities)
  probabilities <- predictions$probabilities
  flagged <- comparisons[probabilities > threshold]

  # Model info - be honest about what this is
  model_info <- list(
    method_type = "heuristic_scoring",
    model_source = "rule_based",
    n_comparisons = length(comparisons),
    threshold = threshold,
    validation_status = "NOT_VALIDATED",
    note = "This is a heuristic approach, not a trained ML model"
  )

  # Create result object
  result <- structure(
    list(
      probabilities = probabilities,
      flagged_comparisons = flagged,
      feature_weights = if (include_weights) predictions$weights else NULL,
      network_features = network_features,
      model_info = model_info,
      predictions = predictions,
      call = call
    ),
    class = c("gnn_inconsistency", "inconsistency_result")
  )

  return(result)
}


#' Extract Network Features for GNN
#'
#' Internal function to convert NMA network into graph features
#' suitable for GNN processing.
#'
#' @param network A netmeta object
#'
#' @return List with graph features
#' @keywords internal
extract_network_features <- function(network) {

  # Get treatment and comparison information
  treatments <- sort(unique(c(network$treat1, network$treat2)))
  n_treatments <- length(treatments)

  # Create treatment to index mapping
  treatment_to_idx <- setNames(seq_along(treatments) - 1, treatments)

  # Build edge list
  comparisons <- data.frame(
    source = network$treat1,
    target = network$treat2,
    TE = network$TE,
    seTE = network$seTE,
    n = network$n,
    studlab = network$studlab,
    stringsAsFactors = FALSE
  )

  # Aggregate duplicate comparisons
  comparisons_agg <- comparisons %>%
    dplyr::group_by(source, target) %>%
    dplyr::summarise(
      TE = mean(TE, na.rm = TRUE),
      seTE = sqrt(sum(seTE^2, na.rm = TRUE)) / dplyr::n(),
      n_studies = dplyr::n(),
      total_n = sum(n, na.rm = TRUE),
      .groups = "drop"
    )

  # Create edge index tensor (for torch)
  edge_index <- rbind(
    cbind(treatment_to_idx[comparisons_agg$source],
          treatment_to_idx[comparisons_agg$target]),
    cbind(treatment_to_idx[comparisons_agg$target],
          treatment_to_idx[comparisons_agg$source])
  )

  # Node features: treatment-level statistics
  node_features <- calculate_node_features(network, treatments)

  # Edge features: comparison-level statistics
  edge_features <- cbind(
    comparisons_agg$TE,
    comparisons_agg$seTE,
    log(comparisons_agg$n_studies + 1),
    log(comparisons_agg$total_n + 1)
  )

  # Normalize features
  edge_features <- scale_features(edge_features)
  node_features <- scale_features(node_features)

  # Graph structure info
  graph_info <- list(
    n_nodes = n_treatments,
    n_edges = nrow(comparisons_agg),
    n_treatments = n_treatments,
    is_connected = check_graph_connectivity(edge_index, n_treatments),
    n_triangles = count_triangles(edge_index, n_treatments)
  )

  return(list(
    treatments = treatments,
    edge_index = edge_index,
    node_features = node_features,
    edge_features = edge_features,
    edge_names = paste(comparisons_agg$source,
                       comparisons_agg$target, sep = "-"),
    comparisons = comparisons_agg,
    graph_info = graph_info
  ))
}


#' Calculate Node Features
#'
#' Internal function to calculate treatment-level features.
#'
#' @param network A netmeta object
#' @param treatments Treatment names
#'
#' @return Matrix of node features
#' @keywords internal
calculate_node_features <- function(network, treatments) {

  n_treatments <- length(treatments)
  features <- matrix(0, nrow = n_treatments, ncol = 5)

  for (i in seq_along(treatments)) {
    t <- treatments[i]

    # Studies involving this treatment
    in_treatment <- (network$treat1 == t | network$treat2 == t)

    # Feature 1: Degree (number of connections)
    connected_treatments <- unique(
      c(network$treat2[in_treatment & network$treat1 == t],
        network$treat1[in_treatment & network$treat2 == t])
    )
    features[i, 1] <- length(connected_treatments)

    # Feature 2: Total sample size
    features[i, 2] <- sum(network$n[in_treatment], na.rm = TRUE)

    # Feature 3: Mean effect size
    effects <- c(
      network$TE[in_treatment & network$treat1 == t],
      -network$TE[in_treatment & network$treat2 == t]
    )
    features[i, 3] <- mean(effects, na.rm = TRUE)

    # Feature 4: Standard deviation of effects
    features[i, 4] <- sd(effects, na.rm = TRUE)

    # Feature 5: Number of studies
    features[i, 5] <- sum(in_treatment)
  }

  # Log transform for large-scale features
  features[, 2] <- log(features[, 2] + 1)
  features[, 5] <- log(features[, 5] + 1)

  return(features)
}


#' Scale Features
#'
#' Internal function to normalize features.
#'
#' @param features Feature matrix
#'
#' @return Scaled feature matrix
#' @keywords internal
scale_features <- function(features) {
  if (is.null(features) || length(features) == 0) {
    return(features)
  }

  # Convert to matrix if needed
  if (!is.matrix(features)) {
    features <- as.matrix(features)
  }

  # Standardize each column
  for (j in seq_len(ncol(features))) {
    col_mean <- mean(features[, j], na.rm = TRUE)
    col_sd <- sd(features[, j], na.rm = TRUE)

    if (col_sd > 0) {
      features[, j] <- (features[, j] - col_mean) / col_sd
    }
  }

  return(features)
}


#' Check Graph Connectivity
#'
#' Internal function to check if the graph is connected.
#'
#' @param edge_index Edge index matrix
#' @param n_nodes Number of nodes
#'
#' @return Logical indicating connectivity
#' @keywords internal
check_graph_connectivity <- function(edge_index, n_nodes) {

  if (n_nodes == 0) {
    return(FALSE)
  }

  # Build adjacency list
  adj <- lapply(seq_len(n_nodes), function(i) integer(0))

  for (k in seq_len(nrow(edge_index))) {
    src <- edge_index[k, 1] + 1
    tgt <- edge_index[k, 2] + 1
    adj[[src]] <- c(adj[[src]], tgt)
    adj[[tgt]] <- c(adj[[tgt]], src)
  }

  # BFS from node 1
  visited <- rep(FALSE, n_nodes)
  queue <- 1
  visited[1] <- TRUE

  while (length(queue) > 0) {
    current <- queue[1]
    queue <- queue[-1]

    for (neighbor in adj[[current]]) {
      if (!visited[neighbor]) {
        visited[neighbor] <- TRUE
        queue <- c(queue, neighbor)
      }
    }
  }

  return(all(visited))
}


#' Count Triangles in Graph
#'
#' Internal function to count 3-cycles (triangles).
#'
#' @param edge_index Edge index matrix
#' @param n_nodes Number of nodes
#'
#' @return Number of triangles
#' @keywords internal
count_triangles <- function(edge_index, n_nodes) {

  # Build adjacency matrix
  adj <- matrix(0, nrow = n_nodes, ncol = n_nodes)

  for (k in seq_len(nrow(edge_index))) {
    adj[edge_index[k, 1] + 1, edge_index[k, 2] + 1] <- 1
    adj[edge_index[k, 2] + 1, edge_index[k, 1] + 1] <- 1
  }

  # Count triangles
  count <- 0
  for (i in 1:(n_nodes - 2)) {
    for (j in (i + 1):(n_nodes - 1)) {
      for (k in (j + 1):n_nodes) {
        if (adj[i, j] == 1 && adj[j, k] == 1 && adj[i, k] == 1) {
          count <- count + 1
        }
      }
    }
  }

  return(count)
}


#' Run Heuristic Scoring
#'
#' Internal function to calculate heuristic inconsistency scores
#' based on network features. This is NOT a trained model.
#'
#' FIXES Issue 6.1: Renamed from run_gnn_inference to accurately reflect
#' that this is heuristic scoring, not machine learning inference.
#'
#' @param network_features Extracted graph features
#' @param include_weights Return feature weights
#'
#' @return List with scores and weights
#' @keywords internal
run_heuristic_scoring <- function(network_features, include_weights) {

  n_edges <- nrow(network_features$comparisons)
  comparison_names <- network_features$edge_names

  # Calculate heuristic inconsistency scores based on:
  # 1. Effect size heterogeneity (large z-scores may indicate inconsistency)
  # 2. Network position (central comparisons in more loops)
  # 3. Sample size (smaller samples = more uncertainty)

  probabilities <- numeric(n_edges)
  names(probabilities) <- comparison_names

  # Feature weights (for interpretability)
  weights <- matrix(0, nrow = n_edges, ncol = 4)
  colnames(weights) <- c("effect_heterogeneity", "network_position",
                         "sample_size", "precision")
  rownames(weights) <- comparison_names

  for (i in seq_len(n_edges)) {
    comp <- network_features$comparisons[i, ]

    # Feature 1: Standardized effect size (z-score)
    # Large z-scores may indicate inconsistency
    effect_score <- pmin(abs(comp$TE) / (comp$seTE + 0.001), 5) / 5

    # Feature 2: Network position
    # Comparisons with more studies are more "central" and may accumulate inconsistency
    n_studies <- comp$n_studies
    position_score <- pmin(n_studies / 20, 1)  # More studies = higher score

    # Feature 3: Sample size (inverse - smaller = more uncertain)
    size_score <- 1 - pmin(log(comp$total_n + 1) / 12, 1)

    # Feature 4: Precision (inverse SE - less precise = more uncertain)
    precision_score <- 1 - pmin(1 / (comp$seTE + 0.01) / 20, 1)

    # Combined heuristic score
    probabilities[i] <- 0.35 * effect_score +
                        0.25 * position_score +
                        0.20 * size_score +
                        0.20 * precision_score

    # Store feature weights
    weights[i, ] <- c(effect_score, position_score, size_score, precision_score)
  }

  # Ensure probabilities are in [0, 1]
  probabilities <- pmax(pmin(probabilities, 1), 0)

  return(list(
    probabilities = probabilities,
    weights = if (include_weights) weights else NULL
  ))
}


#' Print Method for GNN/Heuristic Inconsistency Results
#'
#' @param x A gnn_inconsistency object
#' @param top_n Show top N comparisons (default: 5)
#' @param ... Additional arguments
#'
#' @export
#' @keywords internal
print.gnn_inconsistency <- function(x, top_n = 5, ...) {
  cat("Heuristic-Based Inconsistency Detection\n")
  cat("========================================\n\n")

  cat("IMPORTANT: This is a HEURISTIC method, not a trained model.\n")
  cat("The scores are NOT calibrated probabilities.\n\n")

  cat("For validated inconsistency detection, use:\n")
  cat("  - kl_inconsistency() [Recommended]\n")
  cat("  - local_global_hybrid()\n")
  cat("  - bootstrap_inconsistency()\n\n")

  cat("Method Info:\n")
  cat(sprintf("  Type: %s\n", x$model_info$method_type))
  cat(sprintf("  Validation: %s\n", x$model_info$validation_status))
  cat(sprintf("  Comparisons analyzed: %d\n", x$model_info$n_comparisons))
  cat(sprintf("  Threshold: %.2f\n", x$model_info$threshold))
  cat("\n")

  cat("Network Summary:\n")
  cat(sprintf("  Nodes (treatments): %d\n", x$network_features$graph_info$n_nodes))
  cat(sprintf("  Edges (comparisons): %d\n", x$network_features$graph_info$n_edges))
  cat(sprintf("  Connected: %s\n", x$network_features$graph_info$is_connected))
  cat(sprintf("  Triangles: %d\n", x$network_features$graph_info$n_triangles))
  cat("\n")

  # Sort by probability
  sorted_probs <- sort(x$probabilities, decreasing = TRUE)

  cat("Top Inconsistency Probabilities:\n")
  for (i in seq_len(min(top_n, length(sorted_probs)))) {
    comp <- names(sorted_probs)[i]
    prob <- sorted_probs[i]
    flag <- ifelse(prob > x$model_info$threshold, " ***", "")
    cat(sprintf("  %d. %s: %.3f%s\n", i, comp, prob, flag))
  }

  if (length(x$flagged_comparisons) > 0) {
    cat(sprintf("\nFlagged comparisons (n = %d):\n",
                length(x$flagged_comparisons)))
    for (comp in x$flagged_comparisons[1:min(5, length(x$flagged_comparisons))]) {
      cat(sprintf("  - %s (%.3f)\n", comp, x$probabilities[comp]))
    }
  } else {
    cat("\nNo comparisons flagged for inconsistency.\n")
  }

  invisible(x)
}


#' Plot Method for GNN Inconsistency Results
#'
#' @param x A gnn_inconsistency object
#' @param show_attention Include attention visualization (default: TRUE)
#' @param top_n Show top N comparisons (default: NULL for all)
#' @param ... Additional arguments
#'
#' @return A ggplot object or list of ggplots
#' @export
#' @keywords internal
plot.gnn_inconsistency <- function(x, show_attention = TRUE,
                                     top_n = NULL, ...) {
  if (!requireNamespace("ggplot2", quietly = TRUE)) {
    stop("ggplot2 package required for plotting")
  }

  # Prepare data
  plot_df <- data.frame(
    comparison = names(x$probabilities),
    probability = x$probabilities,
    flagged = x$probabilities > x$model_info$threshold,
    stringsAsFactors = FALSE
  )

  # Sort by probability
  plot_df <- plot_df[order(plot_df$probability, decreasing = TRUE), ]

  # Filter to top N
  if (!is.null(top_n) && top_n < nrow(plot_df)) {
    plot_df <- plot_df[1:top_n, ]
  }

  plot_df$comparison <- factor(
    plot_df$comparison,
    levels = plot_df$comparison
  )

  # Main probability plot
  p1 <- ggplot2::ggplot(plot_df, ggplot2::aes(x = comparison, y = probability)) +
    ggplot2::geom_col(ggplot2::aes(fill = flagged)) +
    ggplot2::geom_hline(yintercept = x$model_info$threshold,
                        linetype = "dashed", color = "red", alpha = 0.5) +
    ggplot2::coord_flip() +
    ggplot2::scale_fill_manual(
      values = c("FALSE" = "gray70", "TRUE" = "coral2")
    ) +
    ggplot2::labs(
      title = "GNN Inconsistency Detection",
      subtitle = sprintf("Model: %s | Threshold: %.2f",
                         x$model_info$model_type, x$model_info$threshold),
      x = "Comparison",
      y = "Inconsistency Probability",
      fill = "Flagged"
    ) +
    ggplot2::theme_minimal() +
    ggplot2::theme(
      plot.title = ggplot2::element_text(face = "bold", size = 14)
    )

  if (!show_attention || is.null(x$attention_weights)) {
    return(p1)
  }

  # Attention weights visualization
  attention_df <- as.data.frame(x$attention_weights)
  attention_df$comparison <- rownames(attention_df)

  # Reshape to long format
  attention_long <- reshape2::melt(
    attention_df,
    id.vars = "comparison",
    variable.name = "feature",
    value.name = "weight"
  )

  # Filter to top comparisons
  attention_long <- attention_long[
    attention_long$comparison %in% plot_df$comparison[1:min(10, nrow(plot_df))],
  ]

  p2 <- ggplot2::ggplot(attention_long,
                        ggplot2::aes(x = comparison, y = feature, fill = weight)) +
    ggplot2::geom_tile() +
    ggplot2::scale_fill_gradient2(
      low = "white", mid = "yellow", high = "red",
      midpoint = 0.5
    ) +
    ggplot2::coord_flip() +
    ggplot2::labs(
      title = "Attention Weights",
      x = "Comparison",
      y = "Feature",
      fill = "Weight"
    ) +
    ggplot2::theme_minimal()

  # Combine plots
  if (requireNamespace("patchwork", quietly = TRUE)) {
    return(patchwork::wrap_plots(p1, p2, ncol = 1))
  } else {
    return(list(probabilities = p1, attention = p2))
  }
}


#' Summary Method for GNN Inconsistency Results
#'
#' @param object A gnn_inconsistency object
#' @param ... Additional arguments
#'
#' @export
#' @keywords internal
summary.gnn_inconsistency <- function(object, ...) {
  cat("GNN Inconsistency Detection Summary\n")
  cat("===================================\n\n")

  cat("Model:\n")
  print(object$model_info)
  cat("\n")

  cat("Network:\n")
  cat(sprintf("  Treatments: %d\n", length(object$network_features$treatments)))
  cat(sprintf("  Comparisons: %d\n", length(object$probabilities)))
  cat(sprintf("  Connected: %s\n", object$network_features$graph_info$is_connected))
  cat("\n")

  cat("Probabilities:\n")
  probs <- summary(object$probabilities)
  print(probs)
  cat("\n")

  cat(sprintf("Flagged: %d/%d comparisons above threshold (%.2f)\n",
              length(object$flagged_comparisons),
              length(object$probabilities),
              object$model_info$threshold))

  invisible(object)
}
