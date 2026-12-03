#' Visualization Functions for nmaconsistent
#'
#' Enhanced plotting functions for inconsistency detection results

#' Plot Method Comparison
#'
#' Creates a comparison plot showing results from multiple inconsistency
#' detection methods side by side.
#'
#' @param results List of inconsistency detection results
#' @param network_name Optional name for the network
#' @param include_gnn Include GNN/heuristic results (default: FALSE)
#'
#' @return A ggplot2 object showing method comparison
#' @export
#' @examples
#' \dontrun{
#' results <- list(
#'   kl = kl_inconsistency(network),
#'   hybrid = local_global_hybrid(network),
#'   bootstrap = bootstrap_inconsistency(network)
#' )
#' plot_method_comparison(results)
#' }
plot_method_comparison <- function(results, network_name = "Network", include_gnn = FALSE) {

  # Prepare comparison data
  comparison_data <- prepare_comparison_data(results, include_gnn)

  # Create visualization
  p <- ggplot2::ggplot(comparison_data, ggplot2::aes(x = method, y = value)) +
    ggplot2::geom_col(ggplot2::aes(fill = detected), alpha = 0.8) +
    ggplot2::geom_hline(yintercept = 0.05, linetype = "dashed",
                        color = "red", size = 0.5) +
    ggplot2::facet_wrap(~metric, scales = "free_y", ncol = 2) +
    ggplot2::scale_fill_manual(
      values = c("Detected" = "#E41A1C", "Not Detected" = "#377EB8"),
      name = "Inconsistency"
    ) +
    ggplot2::labs(
      title = paste("Inconsistency Detection Comparison:", network_name),
      subtitle = "Comparison across methods (lower p-value = stronger evidence)",
      x = "Method",
      y = "Value"
    ) +
    ggplot2::theme_minimal() +
    ggplot2::theme(
      plot.title = ggplot2::element_text(face = "bold", size = 14),
      axis.text.x = ggplot2::element_text(angle = 45, hjust = 1),
      legend.position = "bottom"
    )

  return(p)
}


#' Prepare Comparison Data for Plotting
#'
#' Internal function to prepare data for method comparison plots.
#'
#' @param results List of inconsistency detection results
#' @param include_gnn Include GNN results
#' @return Data frame in long format for ggplot2
#' @keywords internal
prepare_comparison_data <- function(results, include_gnn = FALSE) {

  # Extract relevant information from each result
  comparison_list <- list()

  for (method_name in names(results)) {
    res <- results[[method_name]]

    # Skip if error
    if (!is.null(res$error)) next

    # Skip GNN if not requested
    if (!include_gnn && method_name == "gnn") next

    # Determine detection status
    detected <- if (!is.null(res$detected)) {
      ifelse(res$detected, "Detected", "Not Detected")
    } else {
      "Unknown"
    }

    # Get p-value
    p_val <- if (!is.null(res$p_value)) res$p_value else NA

    # Add to list
    comparison_list[[length(comparison_list) + 1]] <- data.frame(
      method = pretty_method_name(method_name),
      metric = "P-value",
      value = -log10(p_val + 0.0001),  # Log scale for better visualization
      detected = detected,
      stringsAsFactors = FALSE
    )

    # Add runtime if available
    if (!is.null(res$runtime)) {
      comparison_list[[length(comparison_list) + 1]] <- data.frame(
        method = pretty_method_name(method_name),
        metric = "Runtime (s)",
        value = res$runtime,
        detected = detected,
        stringsAsFactors = FALSE
      )
    }
  }

  if (length(comparison_list) == 0) {
    return(data.frame(
      method = character(0),
      metric = character(0),
      value = numeric(0),
      detected = character(0)
    ))
  }

  do.call(rbind, comparison_list)
}


#' Pretty Method Names
#'
#' Converts internal method names to pretty display names.
#'
#' @param method Internal method name
#' @return Pretty method name
#' @keywords internal
pretty_method_name <- function(method) {
  pretty_names <- c(
    "kl_divergence" = "KL Divergence",
    "kl" = "KL Divergence",
    "local_global_hybrid" = "Local-Global Hybrid",
    "hybrid" = "Local-Global Hybrid",
    "bayesian_ppp" = "Bayesian PPP",
    "bootstrap" = "Bootstrap",
    "contrast_based" = "Contrast-Based",
    "contrast" = "Contrast-Based",
    "gnn" = "GNN/Heuristic",
    "dbt" = "DBT (Standard)"
  )

  pretty_names[method %||% method]
}


#' Plot Inconsistency Heatmap
#'
#' Creates a heatmap showing inconsistency patterns across network comparisons.
#'
#' @param result An inconsistency detection result with comparison-level data
#' @param threshold Significance threshold for highlighting (default: 0.05)
#'
#' @return A ggplot2 heatmap
#' @export
#' @examples
#' \dontrun{
#' result <- contrast_inconsistency(network)
#' plot_inconsistency_heatmap(result)
#' }
plot_inconsistency_heatmap <- function(result, threshold = 0.05) {

  # Extract comparison-level data
  if (!is.null(result$inconsistency_estimates)) {
    comp_data <- result$inconsistency_estimates
  } else if (!is.null(result$significant_comparisons)) {
    comp_data <- result$significant_comparisons
  } else {
    stop("Result does not contain comparison-level data for heatmap")
  }

  # Ensure required columns exist
  if (!all(c("comparison", "p_value") %in% names(comp_data))) {
    stop("Comparison data must contain 'comparison' and 'p_value' columns")
  }

  # Create heatmap data
  heatmap_data <- comp_data
  heatmap_data$significant <- heatmap_data$p_value < threshold
  heatmap_data$neg_log_p <- -log10(heatmap_data$p_value + 0.0001)

  # Create plot
  p <- ggplot2::ggplot(heatmap_data, ggplot2::aes(x = 1, y = comparison)) +
    ggplot2::geom_tile(ggplot2::aes(fill = neg_log_p), color = "white") +
    ggplot2::geom_text(ggplot2::aes(label = sprintf("%.3f", p_value)),
                       color = ifelse(heatmap_data$significant, "white", "black"),
                       size = 3.5) +
    ggplot2::scale_fill_gradient2(
      low = "white", mid = "yellow", high = "red",
      midpoint = 1.3,  # Corresponds to p = 0.05
      name = "-log10(p)"
    ) +
    ggplot2::labs(
      title = "Inconsistency Heatmap",
      subtitle = sprintf("P-values by comparison (red = significant at %.2f)", threshold),
      x = "",
      y = "Comparison"
    ) +
    ggplot2::theme_minimal() +
    ggplot2::theme(
      axis.text.x = ggplot2::element_blank(),
      axis.ticks.x = ggplot2::element_blank(),
      panel.grid = ggplot2::element_blank(),
      plot.title = ggplot2::element_text(face = "bold")
    ) +
    ggplot2::coord_fixed(ratio = 0.5)

  return(p)
}


#' Plot Network Graph with Inconsistency
#'
#' Creates a network graph highlighting comparisons with detected inconsistency.
#'
#' @param network A netmeta object
#' @param inconsistency_result Result from inconsistency detection
#' @param layout Network layout algorithm (default: "circle")
#'
#' @return A ggplot2 network graph
#' @export
#' @examples
#' \dontrun{
#' result <- kl_inconsistency(network)
#' plot_network_with_inconsistency(network, result)
#' }
plot_network_with_inconsistency <- function(network, inconsistency_result,
                                             layout = "circle") {

  # Extract treatment names
  treatments <- network$treats
  n_treatments <- length(treatments)

  # Create coordinates based on layout
  coords <- switch(layout,
    "circle" = {
      # Circular layout
      angles <- seq(0, 2 * pi, length.out = n_treatments + 1)[1:n_treatments]
      data.frame(
        x = cos(angles),
        y = sin(angles),
        treatment = treatments
      )
    },
    {
      # Default to circular
      angles <- seq(0, 2 * pi, length.out = n_treatments + 1)[1:n_treatments]
      data.frame(
        x = cos(angles),
        y = sin(angles),
        treatment = treatments
      )
    }
  )

  # Get comparisons from network
  comparisons <- unique(network$studies[, c("treat1", "treat2")])

  # Determine which comparisons have inconsistency
  flagged_comparisons <- get_flagged_comparisons(inconsistency_result)

  # Add edge data
  comparisons$inconsistent <- apply(comparisons, 1, function(row) {
    comp <- paste(sort(c(row["treat1"], row["treat2"])), collapse = "-")
    comp %in% flagged_comparisons
  })

  # Merge with coordinates
  edges <- merge(comparisons, coords, by.x = "treat1", by.y = "treatment", all.x = TRUE)
  edges <- merge(edges, coords, by.x = "treat2", by.y = "treatment",
                 suffixes = c(".1", ".2"), all.x = TRUE)

  # Create plot
  p <- ggplot2::ggplot() +
    # Edges
    ggplot2::geom_segment(
      data = edges,
      ggplot2::aes(x = x.1, y = y.1, xend = x.2, yend = y.2,
                   color = inconsistent, size = inconsistent),
      alpha = 0.7
    ) +
    # Nodes
    ggplot2::geom_point(
      data = coords,
      ggplot2::aes(x = x, y = y),
      size = 8, shape = 21, fill = "white", color = "black"
    ) +
    # Node labels
    ggplot2::geom_text(
      data = coords,
      ggplot2::aes(x = x, y = y, label = treatment),
      size = 3
    ) +
    ggplot2::scale_color_manual(
      values = c("FALSE" = "gray70", "TRUE" = "red"),
      name = "Inconsistency"
    ) +
    ggplot2::scale_size_manual(
      values = c("FALSE" = 0.5, "TRUE" = 1.5),
      guide = "none"
    ) +
    ggplot2::labs(
      title = "Network Graph with Inconsistency Highlighted",
      subtitle = sprintf("Red edges indicate detected inconsistency (%d/%d)",
                        sum(edges$inconsistent), nrow(edges))
    ) +
    ggplot2::theme_void() +
    ggplot2::theme(
      plot.title = ggplot2::element_text(face = "bold", hjust = 0.5),
      plot.subtitle = ggplot2::element_text(hjust = 0.5),
      legend.position = "bottom"
    ) +
    ggplot2::coord_fixed()

  return(p)
}


#' Get Flagged Comparisons from Result
#'
#' Extracts comparisons flagged as having inconsistency from various result types.
#'
#' @param result Inconsistency detection result
#' @return Character vector of comparison identifiers
#' @keywords internal
get_flagged_comparisons <- function(result) {

  flagged <- character(0)

  # From KL divergence
  if (!is.null(result$flagged_loops)) {
    flagged <- c(flagged, result$flagged_loops)
  }

  # From hybrid method
  if (!is.null(result$significant_comparisons)) {
    flagged <- c(flagged, result$significant_comparisons)
  }

  # From contrast-based
  if (!is.null(result$inconsistency_estimates)) {
    sig_comps <- result$inconsistency_estimates$comparison[
      result$inconsistency_estimates$significant
    ]
    flagged <- c(flagged, sig_comps)
  }

  return(unique(flagged))
}


#' Plot Validation Results
#'
#' Creates visualization of validation study results.
#'
#' @param validation_results Output from run_quick_validation() or run_simulation_validation()
#' @param metrics Metrics to plot (default: c("power", "type_I_error"))
#'
#' @return A ggplot2 comparison plot
#' @export
#' @examples
#' \dontrun{
#' results <- run_quick_validation()
#' plot_validation_results(results)
#' }
plot_validation_results <- function(validation_results,
                                     metrics = c("power", "type_I_error")) {

  perf_data <- validation_results$performance

  # Reshape to long format
  long_data <- reshape2::melt(
    perf_data,
    id.vars = "method",
    measure.vars = metrics,
    variable.name = "metric",
    value.name = "value"
  )

  # Add target lines
  targets <- data.frame(
    metric = c("power", "type_I_error"),
    target = c(0.80, 0.10)
  )

  long_data <- merge(long_data, targets, by = "metric", all.x = TRUE)

  # Create plot
  p <- ggplot2::ggplot(long_data, ggplot2::aes(x = method, y = value, fill = method)) +
    ggplot2::geom_bar(stat = "identity", alpha = 0.8) +
    ggplot2::geom_hline(
      data = targets,
      ggplot2::aes(yintercept = target),
      linetype = "dashed",
      color = "red",
      size = 0.5
    ) +
    ggplot2::facet_wrap(~metric, scales = "free_y") +
    ggplot2::labs(
      title = "Validation Results Performance",
      subtitle = "Dashed red lines indicate target performance",
      x = "Method",
      y = "Value"
    ) +
    ggplot2::theme_minimal() +
    ggplot2::theme(
      plot.title = ggplot2::element_text(face = "bold"),
      axis.text.x = ggplot2::element_text(angle = 45, hjust = 1),
      legend.position = "none"
    )

  return(p)
}


#' Create Method Comparison Report
#'
#' Generates a comprehensive multi-panel plot comparing all methods.
#'
#' @param results List of inconsistency detection results
#' @param network_name Optional network name
#' @param include_gnn Include GNN results (default: FALSE)
#'
#' @return A patchwork combined plot
#' @export
#' @examples
#' \dontrun{
#' results <- run_all_methods(network)
#' create_comparison_report(results)
#' }
create_comparison_report <- function(results, network_name = "Network",
                                     include_gnn = FALSE) {

  plots <- list()

  # 1. Method comparison bar plot
  plots$comparison <- plot_method_comparison(results, network_name, include_gnn)

  # 2. P-value comparison
  p_data <- prepare_p_value_comparison(results)
  plots$p_values <- plot_p_value_comparison(p_data)

  # 3. Runtime comparison
  r_data <- prepare_runtime_comparison(results)
  plots$runtime <- plot_runtime_comparison(r_data)

  # 4. Detection consensus
  plots$consensus <- plot_detection_consensus(results)

  # Combine using patchwork
  combined <- patchwork::wrap_plots(
    plots$comparison,
    plots$p_values,
    plots$runtime,
    plots$consensus,
    ncol = 2,
    guides = "collect"
  ) +
    patchwork::plot_annotation(
      title = paste("Comprehensive Method Comparison Report:", network_name),
      theme = ggplot2::theme(plot.title = ggplot2::element_text(face = "bold", size = 16))
    )

  return(combined)
}


#' Prepare P-Value Comparison Data
#'
#' @param results List of results
#' @return Data frame with p-values
#' @keywords internal
prepare_p_value_comparison <- function(results) {

  p_list <- list()

  for (method in names(results)) {
    res <- results[[method]]
    if (!is.null(res$p_value) && !is.na(res$p_value)) {
      p_list[[method]] <- data.frame(
        method = pretty_method_name(method),
        p_value = res$p_value,
        significant = res$p_value < 0.05,
        stringsAsFactors = FALSE
      )
    }
  }

  if (length(p_list) == 0) return(NULL)
  do.call(rbind, p_list)
}


#' Plot P-Value Comparison
#'
#' @param p_data P-value data
#' @return ggplot2 object
#' @keywords internal
plot_p_value_comparison <- function(p_data) {

  if (is.null(p_data) || nrow(p_data) == 0) {
    return(ggplot2::ggplot() +
      ggplot2::annotate("text", x = 0.5, y = 0.5,
                       label = "No p-value data available") +
      ggplot2::theme_void())
  }

  ggplot2::ggplot(p_data, ggplot2::aes(x = reorder(method, -p_value), y = p_value)) +
    ggplot2::geom_col(ggplot2::aes(fill = significant), alpha = 0.8) +
    ggplot2::geom_hline(yintercept = 0.05, linetype = "dashed",
                        color = "red", size = 0.8) +
    ggplot2::scale_fill_manual(
      values = c("TRUE" = "#E41A1C", "FALSE" = "#377EB8"),
      name = "Significant\n(p < 0.05)"
    ) +
    ggplot2::coord_flip() +
    ggplot2::labs(
      title = "P-Value Comparison",
      x = "Method",
      y = "P-value"
    ) +
    ggplot2::theme_minimal()
}


#' Prepare Runtime Comparison Data
#'
#' @param results List of results
#' @return Data frame with runtimes
#' @keywords internal
prepare_runtime_comparison <- function(results) {

  r_list <- list()

  for (method in names(results)) {
    res <- results[[method]]
    if (!is.null(res$runtime) && !is.na(res$runtime)) {
      r_list[[method]] <- data.frame(
        method = pretty_method_name(method),
        runtime = res$runtime,
        stringsAsFactors = FALSE
      )
    }
  }

  if (length(r_list) == 0) return(NULL)
  do.call(rbind, r_list)
}


#' Plot Runtime Comparison
#'
#' @param r_data Runtime data
#' @return ggplot2 object
#' @keywords internal
plot_runtime_comparison <- function(r_data) {

  if (is.null(r_data) || nrow(r_data) == 0) {
    return(ggplot2::ggplot() +
      ggplot2::annotate("text", x = 0.5, y = 0.5,
                       label = "No runtime data available") +
      ggplot2::theme_void())
  }

  ggplot2::ggplot(r_data, ggplot2::aes(x = reorder(method, -runtime), y = runtime)) +
    ggplot2::geom_col(fill = "#4DAF4A", alpha = 0.8) +
    ggplot2::geom_text(ggplot2::aes(label = sprintf("%.2f s", runtime)),
                       hjust = -0.2, size = 3.5) +
    ggplot2::coord_flip() +
    ggplot2::labs(
      title = "Runtime Comparison",
      x = "Method",
      y = "Runtime (seconds)"
    ) +
    ggplot2::theme_minimal() +
    ggplot2::ylim(0, max(r_data$runtime) * 1.2)
}


#' Plot Detection Consensus
#'
#' Shows which methods detected inconsistency.
#'
#' @param results List of results
#' @return ggplot2 object
#' @keywords internal
plot_detection_consensus <- function(results) {

  consensus_data <- data.frame(
    method = character(0),
    detected = logical(0)
  )

  for (method in names(results)) {
    res <- results[[method]]
    if (!is.null(res$detected)) {
      consensus_data <- rbind(consensus_data, data.frame(
        method = pretty_method_name(method),
        detected = res$detected,
        stringsAsFactors = FALSE
      ))
    }
  }

  if (nrow(consensus_data) == 0) {
    return(ggplot2::ggplot() +
      ggplot2::annotate("text", x = 0.5, y = 0.5,
                       label = "No detection data available") +
      ggplot2::theme_void())
  }

  consensus_data$detected_label <- ifelse(consensus_data$detected, "Yes", "No")
  n_detect <- sum(consensus_data$detected)

  ggplot2::ggplot(consensus_data,
                  ggplot2::aes(x = reorder(method, -as.numeric(detected)),
                               y = as.numeric(detected), fill = detected)) +
    ggplot2::geom_col(alpha = 0.8) +
    ggplot2::geom_text(ggplot2::aes(label = detected_label), hjust = 0.5, size = 4) +
    ggplot2::scale_fill_manual(
      values = c("TRUE" = "#E41A1C", "FALSE" = "#377EB8"),
      name = "Inconsistency Detected",
      labels = c("No", "Yes")
    ) +
    ggplot2::scale_y_continuous(
      limits = c(0, 1.2),
      breaks = c(0, 1),
      labels = c("No", "Yes")
    ) +
    ggplot2::coord_flip() +
    ggplot2::labs(
      title = sprintf("Detection Consensus (%d/%d methods)", n_detect, nrow(consensus_data)),
      x = "Method",
      y = ""
    ) +
    ggplot2::theme_minimal() +
    ggplot2::theme(
      axis.text.y = ggplot2::element_text(),
      legend.position = "bottom"
    )
}
